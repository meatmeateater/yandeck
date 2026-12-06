import XCTest
@testable import YanDeck

final class CardGeneratorAndStreakTests: XCTestCase {
    func testStreakCalculatorComputesCurrentLongestAnd7DayBuckets() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = cal.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))

        let dayOffsets = [0, -1, -2, -5, -6] // current streak 3 days (today, -1, -2); earlier 2 days (-5, -6)
        let sessions = dayOffsets.map { offset in
            let d = cal.date(byAdding: .day, value: offset, to: today)!
            return SessionSnapshot(studiedAt: d, totalCards: 10, correctCards: 8)
        }

        let summary = StreakCalculator.calculate(sessions: sessions, now: today, calendar: cal)
        XCTAssertEqual(summary.currentStreakDays, 3)
        XCTAssertEqual(summary.longestStreakDays, 3)
        XCTAssertEqual(summary.totalCardsStudied, 50)
        XCTAssertEqual(summary.averageAccuracyPercent, 80)
        XCTAssertEqual(summary.last7Days.count, 7)
        XCTAssertEqual(summary.last7Days.last?.cardsStudied, 10)
    }

    func testStreakCalculatorResetsCurrentStreakWhenMissedTodayAndYesterday() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = cal.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        let threeDaysAgo = cal.date(byAdding: .day, value: -3, to: today)!
        let fourDaysAgo = cal.date(byAdding: .day, value: -4, to: today)!

        let sessions = [
            SessionSnapshot(studiedAt: threeDaysAgo, totalCards: 5, correctCards: 5),
            SessionSnapshot(studiedAt: fourDaysAgo, totalCards: 5, correctCards: 5)
        ]

        let summary = StreakCalculator.calculate(sessions: sessions, now: today, calendar: cal)
        XCTAssertEqual(summary.currentStreakDays, 0)
        XCTAssertEqual(summary.longestStreakDays, 2)
    }
}
