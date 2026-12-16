import Foundation

struct FSRSState: Equatable {
    var difficulty: Double
    var stability: Double
    var repetition: Int
    var lastReviewedAt: Date?
    var mastery: MasteryLevel

    init(
        difficulty: Double = 5.0,
        stability: Double = 0.0,
        repetition: Int = 0,
        lastReviewedAt: Date? = nil,
        mastery: MasteryLevel = .unlearned
    ) {
        self.difficulty = min(max(difficulty, 1.0), 10.0)
        self.stability = max(0.0, stability)
        self.repetition = max(0, repetition)
        self.lastReviewedAt = lastReviewedAt
        self.mastery = mastery
    }

    init(card: Flashcard) {
        self.difficulty = min(max(card.fsrsDifficulty, 1.0), 10.0)
        let migratedStability = card.fsrsStability > 0 ? card.fsrsStability : max(0.0, card.srsIntervalDays)
        self.stability = migratedStability
        self.repetition = card.srsRepetition
        self.lastReviewedAt = card.lastReviewedAt
        self.mastery = card.mastery
    }

    var isNewCard: Bool {
        repetition == 0 && lastReviewedAt == nil && stability <= 0
    }
}

struct DailyQueueResult {
    let dueReviews: [Flashcard]
    let newCardsForToday: [Flashcard]
    let remainingNewPoolCount: Int
    let overdueCount: Int
    let dailyNewLimit: Int

    var combinedQueue: [Flashcard] {
        dueReviews + newCardsForToday
    }

    var needsBacklogSmoothing: Bool {
        dueReviews.count >= 35
    }
}

enum FSRSEngine {
    static let dailyNewLimitKey = "yandeck.fsrs.dailyNewLimit"
    static let targetRetentionKey = "yandeck.fsrs.targetRetention"
    static let defaultDailyNewLimit = 15
    static let defaultTargetRetention = 0.90

    private static let againDelaySeconds: TimeInterval = 10 * 60
    private static let factor = 19.0 / 81.0
    private static let decay = -0.5

    static var configuredDailyNewLimit: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: dailyNewLimitKey)
            return stored > 0 ? min(max(stored, 5), 50) : defaultDailyNewLimit
        }
        set {
            UserDefaults.standard.set(min(max(newValue, 5), 50), forKey: dailyNewLimitKey)
        }
    }

    static var configuredTargetRetention: Double {
        get {
            let stored = UserDefaults.standard.double(forKey: targetRetentionKey)
            return (0.80...0.97).contains(stored) ? stored : defaultTargetRetention
        }
        set {
            UserDefaults.standard.set(min(max(newValue, 0.80), 0.97), forKey: targetRetentionKey)
        }
    }

    /// Power-law forgetting curve R(t, S) = (1 + 19/81 * t / S)^(-0.5)
    static func retrievability(elapsedDays: Double, stability: Double) -> Double {
        guard stability > 0 else { return 0.0 }
        let t = max(0.0, elapsedDays)
        return pow(1.0 + factor * (t / stability), decay)
    }

    static func intervalDays(forStability stability: Double, targetRetention: Double = defaultTargetRetention) -> Double {
        let clampedRetention = min(max(targetRetention, 0.75), 0.98)
        let raw = (stability / factor) * (pow(clampedRetention, 1.0 / decay) - 1.0)
        return max(1.0, round(raw))
    }

    static func review(
        state: FSRSState,
        rating: SRSRating,
        now: Date = Date(),
        targetRetention: Double = defaultTargetRetention
    ) -> (state: FSRSState, nextReviewAt: Date, intervalDays: Double) {
        if state.isNewCard {
            return reviewNewCard(rating: rating, now: now, targetRetention: targetRetention)
        }

        let elapsedDays: Double
        if let last = state.lastReviewedAt {
            elapsedDays = max(0.0, now.timeIntervalSince(last) / 86_400.0)
        } else {
            elapsedDays = max(1.0, state.stability)
        }

        let currentS = max(0.4, state.stability)
        let r = retrievability(elapsedDays: elapsedDays, stability: currentS)

        // Mean-reverting difficulty update eliminates SM-2 "Ease Hell"
        let ratingOffset = Double(rating.rawValue) - 2.0
        let rawNextD = state.difficulty - 0.72 * ratingOffset
        let nextD = min(max(0.95 * rawNextD + 0.05 * 4.9, 1.0), 10.0)

        if rating == .again {
            let lapseS = max(
                0.4,
                min(currentS * 0.5, 0.45 * pow(nextD, -0.25) * (pow(currentS + 1.0, 0.35) - 1.0) * exp(0.25 * (1.0 - r)) + 0.4)
            )
            let nextState = FSRSState(
                difficulty: nextD,
                stability: lapseS,
                repetition: max(1, state.repetition),
                lastReviewedAt: now,
                mastery: .learning
            )
            return (nextState, now.addingTimeInterval(againDelaySeconds), 0.0)
        }

        let hardModifier: Double = rating == .hard ? 0.80 : 1.0
        let easyModifier: Double = rating == .easy ? 1.32 : 1.0
        let sInc = exp(1.85)
            * (11.0 - nextD)
            * pow(currentS, -0.14)
            * (exp(0.94 * (1.0 - r)) - 1.0)
            * hardModifier
            * easyModifier

        let nextS = max(currentS + 0.5, currentS * (1.0 + max(0.15, sInc)))
        let nextInterval = intervalDays(forStability: nextS, targetRetention: targetRetention)
        let mastery: MasteryLevel = nextS >= 14.0 ? .mastered : .learning

        let nextState = FSRSState(
            difficulty: nextD,
            stability: nextS,
            repetition: state.repetition + 1,
            lastReviewedAt: now,
            mastery: mastery
        )
        return (nextState, now.addingTimeInterval(nextInterval * 86_400.0), nextInterval)
    }

    private static func reviewNewCard(
        rating: SRSRating,
        now: Date,
        targetRetention: Double
    ) -> (state: FSRSState, nextReviewAt: Date, intervalDays: Double) {
        let initialD: Double
        let initialS: Double

        switch rating {
        case .again:
            initialD = 7.2
            initialS = 0.4
            let state = FSRSState(difficulty: initialD, stability: initialS, repetition: 1, lastReviewedAt: now, mastery: .learning)
            return (state, now.addingTimeInterval(againDelaySeconds), 0.0)
        case .hard:
            initialD = 6.1
            initialS = 1.2
        case .good:
            initialD = 4.9
            initialS = 3.1
        case .easy:
            initialD = 3.5
            initialS = 8.0
        }

        let nextInterval = intervalDays(forStability: initialS, targetRetention: targetRetention)
        let mastery: MasteryLevel = rating == .easy ? .mastered : .learning
        let nextState = FSRSState(
            difficulty: initialD,
            stability: initialS,
            repetition: 1,
            lastReviewedAt: now,
            mastery: mastery
        )
        return (nextState, now.addingTimeInterval(nextInterval * 86_400.0), nextInterval)
    }

    static func intervalLabel(
        for rating: SRSRating,
        state: FSRSState,
        targetRetention: Double = configuredTargetRetention
    ) -> String {
        if rating == .again {
            return "10 分鐘"
        }
        let res = review(state: state, rating: rating, now: Date(), targetRetention: targetRetention)
        let days = Int(round(res.intervalDays))
        if days < 1 { return "今天" }
        if days < 30 { return "\(days) 天" }
        let months = Double(days) / 30.0
        return String(format: "%.1f 個月", months)
    }

    static func apply(
        rating: SRSRating,
        to card: Flashcard,
        now: Date = Date(),
        targetRetention: Double = configuredTargetRetention
    ) {
        let state = FSRSState(card: card)
        let res = review(state: state, rating: rating, now: now, targetRetention: targetRetention)
        card.fsrsDifficulty = res.state.difficulty
        card.fsrsStability = res.state.stability
        card.srsRepetition = res.state.repetition
        card.srsIntervalDays = res.intervalDays
        card.lastReviewedAt = res.state.lastReviewedAt
        card.mastery = res.state.mastery
        card.nextReviewAt = res.nextReviewAt
    }

    static func applyQuizOutcome(isCorrect: Bool, to card: Flashcard, now: Date = Date()) {
        apply(rating: isCorrect ? .good : .again, to: card, now: now)
    }

    static func buildDailyQueue(
        from cards: [Flashcard],
        now: Date = Date(),
        dailyNewLimit: Int = configuredDailyNewLimit,
        calendar: Calendar = .current
    ) -> DailyQueueResult {
        let startOfToday = calendar.startOfDay(for: now)

        let introducedTodayCount = cards.filter { card in
            guard let reviewed = card.lastReviewedAt else { return false }
            return reviewed >= startOfToday && card.srsRepetition <= 1
        }.count

        let dueReviews = cards
            .filter { !FSRSState(card: $0).isNewCard && $0.nextReviewAt <= now }
            .sorted { $0.nextReviewAt < $1.nextReviewAt }

        let allNewCards = cards
            .filter { FSRSState(card: $0).isNewCard }
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt < $1.createdAt
            }

        let remainingQuota = max(0, dailyNewLimit - introducedTodayCount)
        let newForToday = Array(allNewCards.prefix(remainingQuota))
        let overdueThreshold = now.addingTimeInterval(-86_400)
        let overdueCount = dueReviews.filter { $0.nextReviewAt < overdueThreshold }.count

        return DailyQueueResult(
            dueReviews: dueReviews,
            newCardsForToday: newForToday,
            remainingNewPoolCount: max(0, allNewCards.count - newForToday.count),
            overdueCount: overdueCount,
            dailyNewLimit: dailyNewLimit
        )
    }

    @discardableResult
    static func smoothOverdueBacklog(
        cards: [Flashcard],
        keepTodayCount: Int = 15,
        spreadDays: Int = 5,
        now: Date = Date()
    ) -> Int {
        let due = cards
            .filter { !FSRSState(card: $0).isNewCard && $0.nextReviewAt <= now }
            .sorted { $0.nextReviewAt < $1.nextReviewAt }

        guard due.count > keepTodayCount, spreadDays >= 1 else { return 0 }
        let overflow = Array(due.dropFirst(keepTodayCount))
        for (idx, card) in overflow.enumerated() {
            let dayOffset = (idx % spreadDays) + 1
            card.nextReviewAt = now.addingTimeInterval(Double(dayOffset) * 86_400.0)
        }
        return overflow.count
    }

    static func longTermStableCount(in cards: [Flashcard], thresholdDays: Double = 21.0) -> Int {
        cards.filter { max($0.fsrsStability, $0.srsIntervalDays) >= thresholdDays }.count
    }
}
