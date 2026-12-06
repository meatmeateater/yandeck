import XCTest
import SwiftData
import UIKit
@testable import YanDeck

final class DeckPackageCodecTests: XCTestCase {
    private var tempRoot: URL!
    private var store: MediaStore!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("YanDeckCodecTest-\(UUID().uuidString)", isDirectory: true)
        store = MediaStore(baseDirectory: tempRoot)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempRoot)
        super.tearDown()
    }

    func testParseDelimitedTextSupportsTabAndQuotedCSV() {
        let tsv = "apple\t蘋果\tA fruit\nbanana\t香蕉"
        let tsvDrafts = DeckPackageCodec.parseDelimitedText(tsv, fieldDelimiter: "\t")
        XCTAssertEqual(tsvDrafts.count, 2)
        XCTAssertEqual(tsvDrafts[0].term, "apple")
        XCTAssertEqual(tsvDrafts[0].notes, "A fruit")

        let csv = "\"hello, world\",你好世界,Greeting"
        let csvDrafts = DeckPackageCodec.parseDelimitedText(csv, fieldDelimiter: ",")
        XCTAssertEqual(csvDrafts.count, 1)
        XCTAssertEqual(csvDrafts[0].term, "hello, world")
        XCTAssertEqual(csvDrafts[0].definition, "你好世界")
    }

    @MainActor
    func testExportAndImportPackageRoundTripsCardsMediaAndOcclusions() throws {
        let schema = Schema([Folder.self, Tag.self, StudySet.self, Flashcard.self, StudySession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 80))
        let img = renderer.image { ctx in
            UIColor.systemRed.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        }
        let imgFile = try store.saveImage(img)
        let audioFile = try store.saveAudioData(Data([0xAA, 0xBB, 0xCC]))

        let tag = Tag(name: "醫學")
        let set = StudySet(title: "解剖示範組", summary: "含圖文遮罩", tags: [tag])
        let card = Flashcard(
            term: "Heart",
            definition: "心臟",
            notes: "四腔室器官",
            sortOrder: 0,
            isStarred: true,
            frontImageFile: imgFile,
            customAudioFile: audioFile,
            occlusions: [OcclusionRect(x: 0.2, y: 0.2, width: 0.3, height: 0.2, label: "左心室")],
            mastery: .learning,
            srsRepetition: 2,
            srsIntervalDays: 6
        )
        set.cards.append(card)
        context.insert(tag)
        context.insert(set)
        context.insert(card)
        try context.save()

        let exported = try DeckPackageCodec.exportPackage(studySet: set, mediaStore: store)
        let importedSet = try DeckPackageCodec.importPackage(exported, into: context, mediaStore: store)

        XCTAssertEqual(importedSet.title, "解剖示範組")
        XCTAssertEqual(importedSet.tags.map(\.name), ["醫學"])
        XCTAssertEqual(importedSet.cards.count, 1)

        let importedCard = try XCTUnwrap(importedSet.cards.first)
        XCTAssertEqual(importedCard.term, "Heart")
        XCTAssertEqual(importedCard.definition, "心臟")
        XCTAssertTrue(importedCard.isStarred)
        XCTAssertEqual(importedCard.srsRepetition, 2)
        XCTAssertEqual(importedCard.occlusions.count, 1)
        XCTAssertEqual(importedCard.occlusions.first?.label, "左心室")
        XCTAssertNotNil(store.loadImage(fileName: importedCard.frontImageFile))
        XCTAssertNotNil(store.readMediaData(fileName: importedCard.customAudioFile))
    }
}
