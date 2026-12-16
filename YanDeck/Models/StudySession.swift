import Foundation
import SwiftData

enum StudyModeType: String, Codable, CaseIterable, Identifiable {
    case flashcards = "flashcards"
    case learn = "learn"
    case write = "write"
    case match = "match"
    case test = "test"
    case srs = "srs"
    case smartCoach = "smartCoach"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .flashcards: return "翻卡"
        case .learn: return "選擇題"
        case .write: return "拼寫"
        case .match: return "配對"
        case .test: return "小考"
        case .srs: return "間隔記憶"
        case .smartCoach: return "智慧練習"
        }
    }

    /// Distinguishes genuine active recall from passive browsing / short-term spatial match games.
    var isActiveRecallMode: Bool {
        self != .flashcards && self != .match
    }
}

@Model
final class StudySession {
    var id: UUID
    var setTitle: String
    var modeRaw: String
    var studiedAt: Date
    var totalCards: Int
    var correctCards: Int
    var durationSeconds: Int

    init(
        id: UUID = UUID(),
        setTitle: String,
        mode: StudyModeType,
        studiedAt: Date = Date(),
        totalCards: Int,
        correctCards: Int,
        durationSeconds: Int
    ) {
        self.id = id
        self.setTitle = setTitle
        self.modeRaw = mode.rawValue
        self.studiedAt = studiedAt
        self.totalCards = totalCards
        self.correctCards = correctCards
        self.durationSeconds = durationSeconds
    }

    var mode: StudyModeType {
        StudyModeType(rawValue: modeRaw) ?? .flashcards
    }

    var accuracy: Double {
        guard totalCards > 0 else { return 0 }
        return Double(correctCards) / Double(totalCards)
    }
}
