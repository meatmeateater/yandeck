import Foundation
import SwiftData

@Model
final class Flashcard {
    var id: UUID
    var term: String
    var definition: String
    var notes: String
    var sortOrder: Int
    var isStarred: Bool
    var frontImageFile: String?
    var backImageFile: String?
    var customAudioFile: String?
    var occlusionsData: Data?
    var masteryRaw: Int
    var srsRepetition: Int
    var srsIntervalDays: Double
    var srsEaseFactor: Double
    var nextReviewAt: Date
    var createdAt: Date

    var studySet: StudySet?

    init(
        id: UUID = UUID(),
        term: String,
        definition: String,
        notes: String = "",
        sortOrder: Int = 0,
        isStarred: Bool = false,
        frontImageFile: String? = nil,
        backImageFile: String? = nil,
        customAudioFile: String? = nil,
        occlusions: [OcclusionRect] = [],
        mastery: MasteryLevel = .unlearned,
        srsRepetition: Int = 0,
        srsIntervalDays: Double = 0,
        srsEaseFactor: Double = 2.5,
        nextReviewAt: Date = Date(),
        createdAt: Date = Date(),
        studySet: StudySet? = nil
    ) {
        self.id = id
        self.term = term
        self.definition = definition
        self.notes = notes
        self.sortOrder = sortOrder
        self.isStarred = isStarred
        self.frontImageFile = frontImageFile
        self.backImageFile = backImageFile
        self.customAudioFile = customAudioFile
        self.occlusionsData = try? JSONEncoder().encode(occlusions.map { $0.clamped() })
        self.masteryRaw = mastery.rawValue
        self.srsRepetition = srsRepetition
        self.srsIntervalDays = srsIntervalDays
        self.srsEaseFactor = srsEaseFactor
        self.nextReviewAt = nextReviewAt
        self.createdAt = createdAt
        self.studySet = studySet
    }

    var mastery: MasteryLevel {
        get { MasteryLevel(rawValue: masteryRaw) ?? .unlearned }
        set { masteryRaw = newValue.rawValue }
    }

    var occlusions: [OcclusionRect] {
        get {
            guard let occlusionsData else { return [] }
            return (try? JSONDecoder().decode([OcclusionRect].self, from: occlusionsData)) ?? []
        }
        set {
            let normalized = newValue.map { $0.clamped() }
            occlusionsData = normalized.isEmpty ? nil : (try? JSONEncoder().encode(normalized))
        }
    }

    var referencedMediaFiles: [String] {
        [frontImageFile, backImageFile, customAudioFile].compactMap { $0 }
    }

    var hasAnyImage: Bool {
        frontImageFile != nil || backImageFile != nil
    }
}
