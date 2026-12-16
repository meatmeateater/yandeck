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
        XCTAssertEqual(toeicSet.cards.count, 15)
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
}
