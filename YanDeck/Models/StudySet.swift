import Foundation
import SwiftData

struct StudySetMetrics: Equatable {
    let total: Int
    let practiced: Int
    let unpracticed: Int
    let learning: Int
    let mastered: Int
    let starred: Int
    let photoCount: Int
    let coverFile: String?
}

extension StudySet {
    var metrics: StudySetMetrics {
        var practiced = 0
        var learning = 0
        var mastered = 0
        var starred = 0
        var photoCount = 0
        var coverFile: String?
        var coverSortOrder = Int.max
        var coverCreatedAt = Date.distantFuture

        for card in cards {
            let isPracticed = card.hasBeenPracticed
            if isPracticed {
                practiced += 1
            }
            if card.mastery == .mastered {
                mastered += 1
            } else if isPracticed {
                learning += 1
            }
            if card.isStarred {
                starred += 1
            }
            if let file = card.frontImageFile ?? card.backImageFile {
                photoCount += 1
                if card.sortOrder < coverSortOrder || (card.sortOrder == coverSortOrder && card.createdAt < coverCreatedAt) {
                    coverSortOrder = card.sortOrder
                    coverCreatedAt = card.createdAt
                    coverFile = file
                }
            }
        }

        let total = cards.count
        return StudySetMetrics(
            total: total,
            practiced: practiced,
            unpracticed: max(0, total - practiced),
            learning: learning,
            mastered: mastered,
            starred: starred,
            photoCount: photoCount,
            coverFile: coverFile
        )
    }
}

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
