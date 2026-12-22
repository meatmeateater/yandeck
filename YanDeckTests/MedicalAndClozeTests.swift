import XCTest
import SwiftData
@testable import YanDeck

final class MedicalAndClozeTests: XCTestCase {
    private var tempRoot: URL!
    private var store: MediaStore!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("YanDeckCatalogTest-\(UUID().uuidString)", isDirectory: true)
        store = MediaStore(baseDirectory: tempRoot)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempRoot)
        super.tearDown()
    }

    func testMedicalMorphologyAnalyzerDecomposesClinicalTerms() {
        let peri = MedicalMorphologyAnalyzer.analyze("Pericarditis")
        XCTAssertNotNil(peri)
        XCTAssertEqual(peri?.parts.map(\.morpheme), ["peri", "card", "itis"])

        let hepato = MedicalMorphologyAnalyzer.analyze("Hepatomegaly")
        XCTAssertNotNil(hepato)
        XCTAssertTrue(hepato?.formattedSummary.contains("肝") ?? false)
        XCTAssertTrue(hepato?.formattedSummary.contains("腫大") ?? false)

        let brady = MedicalMorphologyAnalyzer.analyze("Bradycardia")
        XCTAssertNotNil(brady)
        XCTAssertEqual(brady?.parts.first?.morpheme, "brady")

        let chole = MedicalMorphologyAnalyzer.analyze("Cholecystectomy")
        XCTAssertNotNil(chole)
        XCTAssertEqual(chole?.parts.last?.morpheme, "ectomy")

        XCTAssertNil(MedicalMorphologyAnalyzer.analyze("apple"))
    }

    func testClozeSentenceEngineSupportsLemmaMatchingAndTextbookExtraction() {
        let prompt = ClozeSentenceEngine.makeCloze(
            term: "comply",
            sentence: "All employees complied with the revised safety policy."
        )
        XCTAssertNotNil(prompt)
        XCTAssertEqual(prompt?.answerInSentence.lowercased(), "complied")
        XCTAssertTrue(prompt?.maskedSentence.contains("______") ?? false)
        XCTAssertFalse(prompt?.maskedSentence.contains("complied") ?? true)

        let candidates = ClozeSentenceEngine.extractWords(from: [
            "Pericarditis causes chest pain during respiration."
        ])
        XCTAssertTrue(candidates.contains(where: { $0.word.caseInsensitiveCompare("Pericarditis") == .orderedSame && $0.isMedicalLikely }))
    }

    @MainActor
    func testCuratedDeckCatalogImportsTOEICAndMedicalAnatomyPacksWithOcclusions() throws {
        let schema = Schema([Folder.self, Tag.self, StudySet.self, Flashcard.self, StudySession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let toeicSet = try CuratedDeckCatalog.importPack(id: "toeic-business-core", into: context, mediaStore: store)
        XCTAssertEqual(toeicSet.cards.count, 50)
        XCTAssertTrue(toeicSet.cards.contains(where: { ClozeSentenceEngine.makeCloze(term: $0.term, sentence: $0.notes) != nil }))

        let medSet = try CuratedDeckCatalog.importPack(id: "medical-roots-anatomy", into: context, mediaStore: store)
        XCTAssertEqual(medSet.cards.count, 14)

        let occludedCards = medSet.cards.filter { !$0.occlusions.isEmpty }
        XCTAssertGreaterThanOrEqual(occludedCards.count, 2)
        for card in occludedCards {
            XCTAssertNotNil(card.frontImageFile)
            XCTAssertGreaterThanOrEqual(card.occlusions.count, 3)
        }
    }

    @MainActor
    func testBuiltInTOEICVocabularyHas300UniqueClozeReadyCardsAndSeedsIdempotently() throws {
        let decks = BuiltInTOEICVocabulary.allDecks
        XCTAssertEqual(decks.count, 6)

        let allEntries = decks.flatMap(\.entries)
        XCTAssertEqual(allEntries.count, 300)

        var seenTerms: Set<String> = []
        var duplicateTerms: [String] = []
        var clozeFailures: [String] = []

        for entry in allEntries {
            XCTAssertFalse(entry.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(entry.definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(entry.posAndUsage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(entry.exampleSentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let normalized = entry.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !seenTerms.insert(normalized).inserted {
                duplicateTerms.append(entry.term)
            }
            if ClozeSentenceEngine.makeCloze(term: entry.term, sentence: entry.exampleSentence) == nil {
                clozeFailures.append("\(entry.term): \(entry.exampleSentence)")
            }
        }

        XCTAssertTrue(duplicateTerms.isEmpty, "Duplicate TOEIC terms found: \(duplicateTerms)")
        XCTAssertEqual(seenTerms.count, 300)
        XCTAssertTrue(clozeFailures.isEmpty, "Cloze failed for terms: \(clozeFailures)")

        let schema = Schema([Folder.self, Tag.self, StudySet.self, Flashcard.self, StudySession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let suiteName = "YanDeckTOEICSeedTest-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        StarterDeckSeeder.seedBuiltInTOEICDecksIfNeeded(context: context, userDefaults: defaults)
        StarterDeckSeeder.seedBuiltInTOEICDecksIfNeeded(context: context, userDefaults: defaults)

        let seededSets = try context.fetch(FetchDescriptor<StudySet>())
        let seededCards = try context.fetch(FetchDescriptor<Flashcard>())
        XCTAssertEqual(seededSets.count, 6)
        XCTAssertEqual(seededCards.count, 300)

        let queue = FSRSEngine.buildDailyQueue(from: seededCards, dailyNewLimit: 15)
        XCTAssertEqual(queue.combinedQueue.count, 15)
    }

    func testPracticeTrackingDistinguishesPracticedAndUnpracticedCards() {
        let now = Date()
        let set = StudySet(title: "練習追蹤測試組")
        let cardA = Flashcard(term: "comply", definition: "遵守", sortOrder: 0, studySet: set)
        let cardB = Flashcard(term: "tentative", definition: "暫定的", sortOrder: 1, studySet: set)
        let cardC = Flashcard(term: "mandatory", definition: "強制的", sortOrder: 2, mastery: .mastered, srsRepetition: 4, lastReviewedAt: now, studySet: set)
        set.cards = [cardA, cardB, cardC]

        XCTAssertFalse(cardA.hasBeenPracticed)
        XCTAssertEqual(cardA.practiceStatusBadgeTitle, "未練習")
        XCTAssertEqual(cardA.practiceTimestampLabel(now: now), "尚未練習")

        FSRSEngine.applyQuizOutcome(isCorrect: true, to: cardA, now: now)
        XCTAssertTrue(cardA.hasBeenPracticed)
        XCTAssertEqual(cardA.practiceStatusBadgeTitle, "練習中")
        XCTAssertTrue(cardA.practiceTimestampLabel(now: now).contains("今天練過"))

        XCTAssertEqual(set.unpracticedCount, 1)
        XCTAssertEqual(set.learningCount, 1)
        XCTAssertEqual(set.masteredCount, 1)
        XCTAssertEqual(set.practicedCount, 2)

        let metrics = set.metrics
        XCTAssertEqual(metrics.total, 3)
        XCTAssertEqual(metrics.unpracticed, 1)
        XCTAssertEqual(metrics.learning, 1)
        XCTAssertEqual(metrics.mastered, 1)
        XCTAssertEqual(metrics.practiced, 2)
    }

    func testFastMultipleChoiceAndMediaCacheEviction() throws {
        let pool = (0..<300).map { idx in
            CardSnapshot(term: "term\(idx)", definition: "def\(idx)")
        }
        let targets = Array(pool.prefix(15))
        let start = CFAbsoluteTimeGetCurrent()
        let questions = QuizEngine.generateMultipleChoice(targets: targets, distractorPool: pool)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0

        XCTAssertEqual(questions.count, 15)
        for q in questions {
            XCTAssertEqual(q.options.count, 4)
            XCTAssertEqual(Set(q.options.map(\.id)).count, 4)
            XCTAssertTrue(q.options.contains(where: { $0.id == q.correctOptionID }))
        }
        XCTAssertLessThan(elapsedMs, 100.0)

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60))
        let img = renderer.image { ctx in
            UIColor.systemPink.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        }
        let file = try store.saveImage(img)
        XCTAssertNotNil(store.loadImage(fileName: file))
        XCTAssertNotNil(store.loadThumbnail(fileName: file))

        store.deleteMedia(fileName: file)
        XCTAssertNil(store.loadImage(fileName: file))
        XCTAssertNil(store.loadThumbnail(fileName: file))
    }

    @MainActor
    func testUpgradeCellDiagramOcclusionsRepairsLegacyRects() throws {
        let schema = Schema([Folder.self, Tag.self, StudySet.self, Flashcard.self, StudySession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let legacy = [
            OcclusionRect(x: 0.36, y: 0.25, width: 0.28, height: 0.14, label: "細胞核"),
            OcclusionRect(x: 0.14, y: 0.58, width: 0.30, height: 0.12, label: "粒線體"),
            OcclusionRect(x: 0.56, y: 0.60, width: 0.30, height: 0.12, label: "高基氏體")
        ]
        let card = Flashcard(
            term: "Eukaryotic Cell Diagram",
            definition: "真核細胞構造圖",
            occlusions: legacy
        )
        context.insert(card)
        try context.save()

        let suiteName = "YanDeckOcclusionRepairTest-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        StarterDeckSeeder.upgradeCellDiagramOcclusionsIfNeeded(context: context, userDefaults: defaults)

        let expected = StarterDeckSeeder.alignedCellDiagramOcclusions
        XCTAssertEqual(card.occlusions.count, 3)
        XCTAssertEqual(card.occlusions[0].y, expected[0].y, accuracy: 0.0001)
        XCTAssertEqual(card.occlusions[1].height, expected[1].height, accuracy: 0.0001)
        XCTAssertEqual(card.occlusions[2].width, expected[2].width, accuracy: 0.0001)
    }

    func testStudySetViewSnapshotAndCardDisplayItemPrecomputeAccurately() {
        let now = Date()
        let folder = Folder(name: "多益高頻單字", colorHex: "#C85278", iconName: "book.closed.fill")
        let dupTag = Tag(name: "多益高頻", colorHex: "#C85278")
        let uniqueTag = Tag(name: "辦公室行政", colorHex: "#8B5897")
        let set = StudySet(title: "多益 01", summary: "測試", folder: folder, tags: [dupTag, uniqueTag])

        let c1 = Flashcard(
            term: "comply",
            definition: "遵守",
            sortOrder: 0,
            isStarred: true,
            occlusions: [OcclusionRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2, label: "A")],
            studySet: set
        )
        let c2 = Flashcard(
            term: "tentative",
            definition: "暫定的",
            sortOrder: 1,
            mastery: .mastered,
            srsRepetition: 3,
            lastReviewedAt: now,
            studySet: set
        )
        let c3 = Flashcard(
            term: "",
            definition: "純圖片背面",
            sortOrder: 2,
            frontImageFile: "sample.jpg",
            studySet: set
        )
        set.cards = [c3, c2, c1] // intentionally unsorted

        var snapshot = StudySetViewSnapshot(studySet: set, now: now)
        XCTAssertEqual(snapshot.allCards.map(\.term), ["comply", "tentative", ""])
        XCTAssertEqual(snapshot.visibleTags.map(\.name), ["辦公室行政"])
        XCTAssertEqual(snapshot.metrics.total, 3)
        XCTAssertEqual(snapshot.metrics.unpracticed, 2)
        XCTAssertEqual(snapshot.metrics.mastered, 1)
        XCTAssertEqual(snapshot.metrics.starred, 1)
        XCTAssertEqual(snapshot.metrics.photoCount, 1)

        XCTAssertEqual(snapshot.filteredCards(for: .unpracticed).count, 2)
        XCTAssertEqual(snapshot.filteredCards(for: .mastered).first?.statusBadgeTitle, "已熟記")
        XCTAssertTrue(snapshot.filteredCards(for: .mastered).first?.timestampLabel.contains("今天練過") ?? false)
        XCTAssertEqual(snapshot.allCards.first?.occlusions.count, 1)
        XCTAssertEqual(snapshot.writableCount(for: snapshot.allCards), 2)

        snapshot.toggleStar(cardID: c2.id)
        XCTAssertEqual(snapshot.metrics.starred, 2)
        XCTAssertEqual(snapshot.filteredCards(for: .starred).count, 2)
    }
}
