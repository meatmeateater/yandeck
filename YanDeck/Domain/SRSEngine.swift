import Foundation

enum SRSRating: Int, CaseIterable, Identifiable {
    case again = 0
    case hard = 1
    case good = 2
    case easy = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .again: return "重來"
        case .hard: return "困難"
        case .good: return "良好"
        case .easy: return "簡單"
        }
    }
}

struct SRSState: Equatable {
    var repetition: Int
    var intervalDays: Double
    var easeFactor: Double
    var mastery: MasteryLevel

    init(
        repetition: Int = 0,
        intervalDays: Double = 0,
        easeFactor: Double = 2.5,
        mastery: MasteryLevel = .unlearned
    ) {
        self.repetition = repetition
        self.intervalDays = intervalDays
        self.easeFactor = max(1.3, easeFactor)
        self.mastery = mastery
    }

    init(card: Flashcard) {
        self.repetition = card.srsRepetition
        self.intervalDays = card.srsIntervalDays
        self.easeFactor = max(1.3, card.srsEaseFactor)
        self.mastery = card.mastery
    }
}

enum SRSEngine {
    static let minimumEaseFactor: Double = 1.3
    private static let againDelaySeconds: TimeInterval = 10 * 60

    static func review(
        state: SRSState,
        rating: SRSRating,
        now: Date = Date()
    ) -> (state: SRSState, nextReviewAt: Date) {
        var nextRep = state.repetition
        var nextInterval = state.intervalDays
        var nextEase = max(minimumEaseFactor, state.easeFactor)
        var nextMastery = state.mastery

        switch rating {
        case .again:
            nextRep = 0
            nextInterval = 0
            nextEase = max(minimumEaseFactor, nextEase - 0.2)
            nextMastery = .learning
            let nextDate = now.addingTimeInterval(againDelaySeconds)
            return (SRSState(repetition: nextRep, intervalDays: nextInterval, easeFactor: nextEase, mastery: nextMastery), nextDate)

        case .hard:
            if nextRep == 0 {
                nextInterval = 0.5
            } else {
                nextInterval = max(1.0, nextInterval * 1.2)
            }
            nextRep += 1
            nextEase = max(minimumEaseFactor, nextEase - 0.15)
            nextMastery = nextInterval >= 7 ? .mastered : .learning

        case .good:
            if nextRep == 0 {
                nextInterval = 1.0
            } else if nextRep == 1 {
                nextInterval = 6.0
            } else {
                nextInterval = max(1.0, round(nextInterval * nextEase))
            }
            nextRep += 1
            nextMastery = nextInterval >= 6 ? .mastered : .learning

        case .easy:
            if nextRep == 0 {
                nextInterval = 4.0
            } else if nextRep == 1 {
                nextInterval = 10.0
            } else {
                nextInterval = max(4.0, round(nextInterval * nextEase * 1.3))
            }
            nextRep += 1
            nextEase = max(minimumEaseFactor, nextEase + 0.15)
            nextMastery = .mastered
        }

        let nextDate = now.addingTimeInterval(nextInterval * 86_400)
        return (
            SRSState(repetition: nextRep, intervalDays: nextInterval, easeFactor: nextEase, mastery: nextMastery),
            nextDate
        )
    }

    static func intervalLabel(for rating: SRSRating, state: SRSState) -> String {
        if rating == .again {
            return "10 分鐘"
        }
        let result = review(state: state, rating: rating, now: Date())
        let days = result.state.intervalDays
        if days < 1.0 {
            let hours = max(1, Int(round(days * 24)))
            return "\(hours) 小時"
        }
        let roundedDays = Int(round(days))
        return "\(roundedDays) 天"
    }

    static func apply(rating: SRSRating, to card: Flashcard, now: Date = Date()) {
        let current = SRSState(card: card)
        let result = review(state: current, rating: rating, now: now)
        card.srsRepetition = result.state.repetition
        card.srsIntervalDays = result.state.intervalDays
        card.srsEaseFactor = result.state.easeFactor
        card.mastery = result.state.mastery
        card.nextReviewAt = result.nextReviewAt
    }
}
