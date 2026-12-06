import XCTest
@testable import YanDeck

final class OcclusionAndGeneratorTests: XCTestCase {
    func testOcclusionRectClampsOutOfBoundsCoordinates() {
        let raw = OcclusionRect(x: -0.2, y: 0.99, width: 1.5, height: 0.001, label: "核仁")
        let clamped = raw.clamped()

        XCTAssertGreaterThanOrEqual(clamped.x, 0.0)
        XCTAssertGreaterThanOrEqual(clamped.y, 0.0)
        XCTAssertLessThanOrEqual(clamped.x + clamped.width, 1.0001)
        XCTAssertLessThanOrEqual(clamped.y + clamped.height, 1.0001)
        XCTAssertGreaterThanOrEqual(clamped.width, 0.03)
        XCTAssertGreaterThanOrEqual(clamped.height, 0.03)
    }

    func testNLPCardGeneratorParsesStructuredLines() {
        let input = """
        1. Ubiquitous : 無所不在的
        - Mitigate - 減輕、緩和
        Resilient\t有韌性的
        """
        let drafts = NLPCardGenerator().extractCards(from: input, maxCount: 10)
        XCTAssertEqual(drafts.count, 3)
        XCTAssertEqual(drafts[0].term, "Ubiquitous")
        XCTAssertEqual(drafts[0].definition, "無所不在的")
        XCTAssertEqual(drafts[1].term, "Mitigate")
        XCTAssertEqual(drafts[2].term, "Resilient")
    }

    func testNLPCardGeneratorExtractsVocabularyFromProse() {
        let prose = "Photosynthesis converts sunlight into chemical energy inside chloroplasts. Mitochondria generate cellular energy."
        let drafts = NLPCardGenerator().extractCards(from: prose, maxCount: 5)
        XCTAssertFalse(drafts.isEmpty)
        XCTAssertTrue(drafts.allSatisfy { !$0.term.isEmpty && !$0.definition.isEmpty })
    }
}
