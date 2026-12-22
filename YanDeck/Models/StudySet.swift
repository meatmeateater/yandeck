import Foundation
import SwiftData

@Model
final class StudySet {
    var id: UUID
    var title: String
    var summary: String
    var frontLang: String
    var backLang: String
    var createdAt: Date
    var updatedAt: Date
    var bestMatchTime: Double?

    var folder: Folder?
    var tags: [Tag]

    @Relationship(deleteRule: .cascade, inverse: \Flashcard.studySet)
    var cards: [Flashcard]

    init(
        id: UUID = UUID(),
        title: String,
        summary: String = "",
        frontLang: String = "en-US",
        backLang: String = "zh-TW",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        bestMatchTime: Double? = nil,
        folder: Folder? = nil,
        tags: [Tag] = []
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.frontLang = frontLang
        self.backLang = backLang
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.bestMatchTime = bestMatchTime
        self.folder = folder
        self.tags = tags
        self.cards = []
    }

    var sortedCards: [Flashcard] {
        cards.sorted {
            if $0.sortOrder != $1.sortOrder {
                return $0.sortOrder < $1.sortOrder
            }
            return $0.createdAt < $1.createdAt
        }
    }

    var starredCards: [Flashcard] {
        sortedCards.filter(\.isStarred)
    }

    func dueCards(asOf now: Date = Date()) -> [Flashcard] {
        sortedCards.filter { $0.nextReviewAt <= now }
    }

    var masteredCount: Int {
        cards.filter { $0.mastery == .mastered }.count
    }

    var practicedCount: Int {
        cards.filter(\.hasBeenPracticed).count
    }

    var unpracticedCount: Int {
        cards.filter { !$0.hasBeenPracticed }.count
    }

    var learningCount: Int {
        cards.filter { $0.hasBeenPracticed && $0.mastery != .mastered }.count
    }

    var allReferencedMediaFiles: [String] {
        cards.flatMap(\.referencedMediaFiles)
    }
}
