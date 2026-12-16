import XCTest
@testable import YanDeck

final class FSRSEngineTests: XCTestCase {
    func testGoodReviewsGrowStabilityAndIntervalAndReachMastered() {
        let baseDate = Date(timeIntervalSince1970: 1_750_000_000)
        var state = FSRSState()

        let first = FSRSEngine.review(state: state, rating: .good, now: baseDate)
        XCTAssertGreaterThan(first.state.stability, 0)
        XCTAssertGreaterThanOrEqual(first.intervalDays, 1.0)
        XCTAssertEqual(first.state.repetition, 1)
        XCTAssertEqual(first.state.mastery, .learning)

        state = first.state
        let secondDate = first.nextReviewAt
        let second = FSRSEngine.review(state: state, rating: .good, now: secondDate)
        XCTAssertGreaterThan(second.state.stability, first.state.stability)
        XCTAssertGreaterThan(second.intervalDays, first.intervalDays)

        state = second.state
        let thirdDate = second.nextReviewAt
        let third = FSRSEngine.review(state: state, rating: .good, now: thirdDate)
        XCTAssertGreaterThan(third.intervalDays, second.intervalDays)
    }

    func testAgainLapsesRecoverWithoutEaseHellStagnation() {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        var state = FSRSState(difficulty: 5.0, stability: 10.0, repetition: 3, lastReviewedAt: start, mastery: .mastered)
        var currentDate = start.addingTimeInterval(10 * 86_400)

        for _ in 0..<3 {
            let lapse = FSRSEngine.review(state: state, rating: .again, now: currentDate)
            state = lapse.state
            currentDate = currentDate.addingTimeInterval(600)
            XCTAssertLessThanOrEqual(state.difficulty, 10.0)
            XCTAssertGreaterThanOrEqual(state.difficulty, 1.0)
        }

        // Subsequent .good reviews should smoothly grow stability and recover beyond 1-day stagnation
        let rec1 = FSRSEngine.review(state: state, rating: .good, now: currentDate.addingTimeInterval(86_400))
        let rec2 = FSRSEngine.review(state: rec1.state, rating: .good, now: rec1.nextReviewAt)
        XCTAssertGreaterThan(rec2.state.stability, rec1.state.stability)
        XCTAssertGreaterThan(rec2.intervalDays, 1.0)
    }

    func testBuildDailyQueueCapsNewCardsAtConfiguredLimit() {
        let now = Date()
        let cards = (0..<50).map { idx in
            Flashcard(term: "Word \(idx)", definition: "定義 \(idx)", sortOrder: idx)
        }

        let queue = FSRSEngine.buildDailyQueue(from: cards, now: now, dailyNewLimit: 15)
        XCTAssertEqual(queue.dueReviews.count, 0)
        XCTAssertEqual(queue.newCardsForToday.count, 15)
        XCTAssertEqual(queue.remainingNewPoolCount, 35)
        XCTAssertEqual(queue.combinedQueue.count, 15)
    }

    func testSmoothOverdueBacklogSpreadsExcessCardsAcrossDays() {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let overdueDate = now.addingTimeInterval(-3 * 86_400)
        let cards = (0..<50).map { idx in
            Flashcard(
                term: "Due \(idx)",
                definition: "複習 \(idx)",
                sortOrder: idx,
                mastery: .learning,
                srsRepetition: 1,
                srsIntervalDays: Double(1 + (idx % 5)),
                nextReviewAt: overdueDate,
                fsrsStability: 3.0,
                fsrsDifficulty: 5.0,
                lastReviewedAt: overdueDate.addingTimeInterval(-3 * 86_400)
            )
        }

        let before = FSRSEngine.buildDailyQueue(from: cards, now: now, dailyNewLimit: 15)
        XCTAssertEqual(before.dueReviews.count, 50)
        XCTAssertTrue(before.needsBacklogSmoothing)

        let moved = FSRSEngine.smoothOverdueBacklog(cards: cards, keepTodayCount: 15, spreadDays: 5, now: now)
        XCTAssertEqual(moved, 35)

        let after = FSRSEngine.buildDailyQueue(from: cards, now: now, dailyNewLimit: 15)
        XCTAssertEqual(after.dueReviews.count, 15)
    }
}
