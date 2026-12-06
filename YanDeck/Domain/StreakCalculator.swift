import Foundation

struct DailyStudyPoint: Identifiable, Equatable {
    let date: Date
    let dayLabel: String
    let cardsStudied: Int
    let sessionsCount: Int

    var id: Date { date }
}

struct StreakSummary: Equatable {
    let currentStreakDays: Int
    let longestStreakDays: Int
    let totalCardsStudied: Int
    let averageAccuracyPercent: Int
    let last7Days: [DailyStudyPoint]
}

struct SessionSnapshot {
    let studiedAt: Date
    let totalCards: Int
    let correctCards: Int

    init(studiedAt: Date, totalCards: Int, correctCards: Int) {
        self.studiedAt = studiedAt
        self.totalCards = totalCards
        self.correctCards = correctCards
    }

    init(session: StudySession) {
        self.studiedAt = session.studiedAt
        self.totalCards = session.totalCards
        self.correctCards = session.correctCards
    }
}

enum StreakCalculator {
    static func calculate(
        sessions: [SessionSnapshot],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> StreakSummary {
        let today = calendar.startOfDay(for: now)

        var cardsByDay: [Date: Int] = [:]
        var sessionsByDay: [Date: Int] = [:]
        var totalCards = 0
        var totalCorrect = 0

        for s in sessions {
            let day = calendar.startOfDay(for: s.studiedAt)
            cardsByDay[day, default: 0] += max(0, s.totalCards)
            sessionsByDay[day, default: 0] += 1
            totalCards += max(0, s.totalCards)
            totalCorrect += max(0, s.correctCards)
        }

        let sortedDays = cardsByDay.keys.sorted()
        let longest = computeLongestStreak(sortedDays: sortedDays, calendar: calendar)
        let current = computeCurrentStreak(activeDays: Set(sortedDays), today: today, calendar: calendar)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hant_TW")
        formatter.dateFormat = "M/d"

        var last7: [DailyStudyPoint] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                last7.append(
                    DailyStudyPoint(
                        date: day,
                        dayLabel: formatter.string(from: day),
                        cardsStudied: cardsByDay[day, default: 0],
                        sessionsCount: sessionsByDay[day, default: 0]
                    )
                )
            }
        }

        let avgAccuracy = totalCards > 0 ? Int(round(Double(totalCorrect) / Double(totalCards) * 100)) : 0
        return StreakSummary(
            currentStreakDays: current,
            longestStreakDays: longest,
            totalCardsStudied: totalCards,
            averageAccuracyPercent: avgAccuracy,
            last7Days: last7
        )
    }

    private static func computeCurrentStreak(activeDays: Set<Date>, today: Date, calendar: Calendar) -> Int {
        guard !activeDays.isEmpty else { return 0 }
        var cursor: Date
        if activeDays.contains(today) {
            cursor = today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), activeDays.contains(yesterday) {
            cursor = yesterday
        } else {
            return 0
        }

        var count = 0
        while activeDays.contains(cursor) {
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }

    private static func computeLongestStreak(sortedDays: [Date], calendar: Calendar) -> Int {
        guard !sortedDays.isEmpty else { return 0 }
        var longest = 1
        var run = 1
        for i in 1..<sortedDays.count {
            let expectedNext = calendar.date(byAdding: .day, value: 1, to: sortedDays[i - 1])
            if expectedNext == sortedDays[i] {
                run += 1
                longest = max(longest, run)
            } else {
                run = 1
            }
        }
        return longest
    }
}
