import XCTest
@testable import YanDeck

final class SRSEngineTests: XCTestCase {
    func testProgressionWithGoodRatingsIncreasesInterval() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var state = SRSState()

        let step1 = SRSEngine.review(state: state, rating: .good, now: now)
        XCTAssertEqual(step1.state.repetition, 1)
        XCTAssertEqual(step1.state.intervalDays, 1.0)
        XCTAssertEqual(step1.state.mastery, .learning)

        state = step1.state
        let step2 = SRSEngine.review(state: state, rating: .good, now: now)
        XCTAssertEqual(step2.state.repetition, 2)
        XCTAssertEqual(step2.state.intervalDays, 6.0)
        XCTAssertEqual(step2.state.mastery, .mastered)

        state = step2.state
        let step3 = SRSEngine.review(state: state, rating: .good, now: now)
        XCTAssertEqual(step3.state.repetition, 3)
        XCTAssertGreaterThan(step3.state.intervalDays, 6.0)
    }

    func testAgainResetsRepetitionAndClampsEaseFactor() {
        let now = Date()
        var state = SRSState(repetition: 5, intervalDays: 30, easeFactor: 1.4, mastery: .mastered)

        let res1 = SRSEngine.review(state: state, rating: .again, now: now)
        XCTAssertEqual(res1.state.repetition, 0)
        XCTAssertEqual(res1.state.intervalDays, 0)
        XCTAssertEqual(res1.state.mastery, .learning)
        XCTAssertGreaterThanOrEqual(res1.state.easeFactor, SRSEngine.minimumEaseFactor)

        state = res1.state
        let res2 = SRSEngine.review(state: state, rating: .again, now: now)
        XCTAssertEqual(res2.state.easeFactor, SRSEngine.minimumEaseFactor, accuracy: 0.0001)
    }
}
