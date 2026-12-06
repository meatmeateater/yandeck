import Foundation
import SwiftData
import WidgetKit

struct WidgetCardItem: Codable, Hashable {
    let term: String
    let definition: String
    let setTitle: String
}

struct WidgetSnapshotPayload: Codable {
    let dueCount: Int
    let streakDays: Int
    let cards: [WidgetCardItem]
    let updatedAt: Date
}

enum WidgetSnapshotStore {
    static let snapshotFileName = "widget_snapshot.json"

    static func snapshotURL() -> URL {
        MediaStore.shared.baseDirectory.appendingPathComponent(snapshotFileName)
    }

    @MainActor
    static func refreshSnapshot(context: ModelContext) {
        let now = Date()
        let cards = (try? context.fetch(FetchDescriptor<Flashcard>())) ?? []
        let sessions = (try? context.fetch(FetchDescriptor<StudySession>())) ?? []

        let dueCount = cards.filter { $0.nextReviewAt <= now }.count
        let streak = StreakCalculator.calculate(sessions: sessions.map(SessionSnapshot.init), now: now).currentStreakDays

        let prioritized = cards
            .filter { !$0.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.nextReviewAt < $1.nextReviewAt }
            .prefix(8)
            .map { card in
                WidgetCardItem(
                    term: card.term,
                    definition: card.definition.isEmpty ? "（圖片單字卡）" : card.definition,
                    setTitle: card.studySet?.title ?? "YanDeck"
                )
            }

        let payload = WidgetSnapshotPayload(
            dueCount: dueCount,
            streakDays: streak,
            cards: Array(prioritized),
            updatedAt: now
        )

        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: snapshotURL(), options: .atomic)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
