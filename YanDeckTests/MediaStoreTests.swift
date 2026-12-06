import XCTest
import UIKit
@testable import YanDeck

final class MediaStoreTests: XCTestCase {
    private var tempRoot: URL!
    private var store: MediaStore!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("YanDeckMediaTest-\(UUID().uuidString)", isDirectory: true)
        store = MediaStore(baseDirectory: tempRoot)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempRoot)
        super.tearDown()
    }

    func testSaveImageDownscalesAndGeneratesThumbnail() throws {
        let largeSize = CGSize(width: 3200, height: 2400)
        let renderer = UIGraphicsImageRenderer(size: largeSize)
        let image = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(origin: .zero, size: largeSize))
        }

        let fileName = try store.saveImage(image)
        XCTAssertTrue(fileName.hasSuffix(".jpg"))

        let savedFull = try XCTUnwrap(store.loadImage(fileName: fileName))
        XCTAssertLessThanOrEqual(max(savedFull.size.width, savedFull.size.height), 1600)

        let savedThumb = try XCTUnwrap(store.loadThumbnail(fileName: fileName))
        XCTAssertLessThanOrEqual(max(savedThumb.size.width, savedThumb.size.height), 300)
    }

    func testDeleteAndOrphanCleanupRemovesUnusedMedia() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        let img = renderer.image { ctx in
            UIColor.systemGreen.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }

        let keepFile = try store.saveImage(img)
        let orphanFile = try store.saveImage(img)
        let audioFile = try store.saveAudioData(Data([0x01, 0x02, 0x03]))

        let removed = store.cleanupOrphanedMedia(referencedFiles: [keepFile])
        XCTAssertGreaterThanOrEqual(removed, 2)
        XCTAssertNotNil(store.loadImage(fileName: keepFile))
        XCTAssertNil(store.loadImage(fileName: orphanFile))
        XCTAssertNil(store.readMediaData(fileName: audioFile))

        store.deleteMedia(fileName: keepFile)
        XCTAssertNil(store.loadImage(fileName: keepFile))
    }
}
