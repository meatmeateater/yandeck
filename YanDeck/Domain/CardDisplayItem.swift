import Foundation
import SwiftUI

enum CardPracticeFilter: String, CaseIterable, Identifiable {
    case all
    case unpracticed
    case learning
    case mastered
    case starred

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .unpracticed: return "未練習"
        case .learning: return "練習中"
        case .mastered: return "已熟記"
        case .starred: return "星號"
        }
    }

    var tintColor: Color {
        switch self {
        case .all: return YanTheme.brandRose
        case .unpracticed: return YanTheme.mutedInk
        case .learning: return YanTheme.apricotWarm
        case .mastered: return YanTheme.berrySuccess
        case .starred: return YanTheme.champagneGold
        }
    }
}

struct TagChipItem: Identifiable, Equatable {
    let id: UUID
    let name: String
    let colorHex: String
}

/// Pure immutable value snapshot of a Flashcard so views and animations never hit SwiftData @Model during frames or transitions.
struct CardDisplayItem: Identifiable, Equatable {
    let id: UUID
    var term: String
    var definition: String
    var notes: String
    var phoneticOrMorphology: String
    let sortOrder: Int
    var isStarred: Bool
    var mastery: MasteryLevel
    var hasBeenPracticed: Bool
    var statusBadgeTitle: String
    var timestampLabel: String
    let frontImageFile: String?
    let backImageFile: String?
    let customAudioFile: String?
    let occlusions: [OcclusionRect]
    let fsrsState: FSRSState
    let studySetTitle: String
    let frontLang: String
    let backLang: String

    var hasAnyImage: Bool {
        frontImageFile != nil || backImageFile != nil
    }

    var isWritable: Bool {
        !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (!definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || backImageFile != nil)
    }

    static func makeList(
        from cards: [Flashcard],
        defaultSetTitle: String = "",
        frontLang: String = "en-US",
        backLang: String = "zh-TW",
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [CardDisplayItem] {
        let todayStart = calendar.startOfDay(for: now)
        let sorted = cards.sorted {
            if $0.sortOrder != $1.sortOrder {
                return $0.sortOrder < $1.sortOrder
            }
            return $0.createdAt < $1.createdAt
        }
        return sorted.map { card in
            makeItem(
                from: card,
                defaultSetTitle: defaultSetTitle,
                frontLang: frontLang,
                backLang: backLang,
                now: now,
                todayStart: todayStart,
                calendar: calendar
            )
        }
    }

    static func makeItem(
        from card: Flashcard,
        defaultSetTitle: String = "",
        frontLang: String = "en-US",
        backLang: String = "zh-TW",
        now: Date = Date(),
        todayStart: Date? = nil,
        calendar: Calendar = .current
    ) -> CardDisplayItem {
        let startOfToday = todayStart ?? calendar.startOfDay(for: now)
        let practiced = card.hasBeenPracticed
        let mastery = card.mastery
        let badge: String
        if mastery == .mastered {
            badge = "已熟記"
        } else if practiced {
            badge = "練習中"
        } else {
            badge = "未練習"
        }

        let timestamp = formatTimestamp(
            hasBeenPracticed: practiced,
            lastReviewedAt: card.lastReviewedAt,
            repetition: card.srsRepetition,
            now: now,
            todayStart: startOfToday,
            calendar: calendar
        )

        return CardDisplayItem(
            id: card.id,
            term: card.term,
            definition: card.definition,
            notes: card.notes,
            phoneticOrMorphology: card.phoneticOrMorphology,
            sortOrder: card.sortOrder,
            isStarred: card.isStarred,
            mastery: mastery,
            hasBeenPracticed: practiced,
            statusBadgeTitle: badge,
            timestampLabel: timestamp,
            frontImageFile: card.frontImageFile,
            backImageFile: card.backImageFile,
            customAudioFile: card.customAudioFile,
            occlusions: card.occlusions,
            fsrsState: FSRSState(card: card),
            studySetTitle: defaultSetTitle.isEmpty ? (card.studySet?.title ?? "") : defaultSetTitle,
            frontLang: frontLang,
            backLang: backLang
        )
    }

    private static func formatTimestamp(
        hasBeenPracticed: Bool,
        lastReviewedAt: Date?,
        repetition: Int,
        now: Date,
        todayStart: Date,
        calendar: Calendar
    ) -> String {
        guard hasBeenPracticed else { return "尚未練習" }
        let base: String
        if let last = lastReviewedAt {
            if calendar.isDate(last, inSameDayAs: now) {
                base = "今天練過"
            } else if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: todayStart).day {
                if days == 1 {
                    base = "昨天練過"
                } else if days > 1 {
                    base = "\(days) 天前練過"
                } else {
                    base = "已練習"
                }
            } else {
                base = "已練習"
            }
        } else {
            base = "已標記"
        }
        return repetition > 0 ? "\(base) · \(repetition)次" : base
    }
}

struct StudySetRowSummary: Identifiable, Equatable {
    let id: UUID
    let title: String
    let summary: String
    let folderID: UUID?
    let folderName: String?
    let folderIcon: String?
    let folderColorHex: String?
    let tagIDs: Set<UUID>
    let metrics: StudySetMetrics
    let updatedAt: Date

    init(studySet: StudySet) {
        self.id = studySet.id
        self.title = studySet.title
        self.summary = studySet.summary
        self.folderID = studySet.folder?.id
        self.folderName = studySet.folder?.name
        self.folderIcon = studySet.folder?.iconName
        self.folderColorHex = studySet.folder?.colorHex
        self.tagIDs = Set(studySet.tags.map(\.id))
        self.metrics = studySet.metrics
        self.updatedAt = studySet.updatedAt
    }
}

struct StudySetViewSnapshot: Equatable {
    let setID: UUID
    let title: String
    let summary: String
    let frontLang: String
    let backLang: String
    let bestMatchTime: Double?
    let folderName: String?
    let folderIcon: String?
    let folderColorHex: String?
    let visibleTags: [TagChipItem]
    var metrics: StudySetMetrics
    let dueCount: Int
    var allCards: [CardDisplayItem]

    init(studySet: StudySet, now: Date = Date()) {
        self.setID = studySet.id
        self.title = studySet.title
        self.summary = studySet.summary
        self.frontLang = studySet.frontLang
        self.backLang = studySet.backLang
        self.bestMatchTime = studySet.bestMatchTime
        self.folderName = studySet.folder?.name
        self.folderIcon = studySet.folder?.iconName
        self.folderColorHex = studySet.folder?.colorHex

        let folderNameLower = studySet.folder?.name ?? ""
        self.visibleTags = studySet.tags
            .filter { folderNameLower.isEmpty || !folderNameLower.localizedCaseInsensitiveContains($0.name) }
            .map { TagChipItem(id: $0.id, name: $0.name, colorHex: $0.colorHex) }

        let rawCards = studySet.cards
        let builtItems = CardDisplayItem.makeList(
            from: rawCards,
            defaultSetTitle: studySet.title,
            frontLang: studySet.frontLang,
            backLang: studySet.backLang,
            now: now
        )
        self.allCards = builtItems
        self.metrics = studySet.metrics
        self.dueCount = FSRSEngine.buildDailyQueue(from: rawCards, now: now).combinedQueue.count
    }

    func filteredCards(for filter: CardPracticeFilter) -> [CardDisplayItem] {
        switch filter {
        case .all:
            return allCards
        case .unpracticed:
            return allCards.filter { !$0.hasBeenPracticed }
        case .learning:
            return allCards.filter { $0.hasBeenPracticed && $0.mastery != .mastered }
        case .mastered:
            return allCards.filter { $0.mastery == .mastered }
        case .starred:
            return allCards.filter(\.isStarred)
        }
    }

    func writableCount(for items: [CardDisplayItem]) -> Int {
        items.filter(\.isWritable).count
    }

    mutating func toggleStar(cardID: UUID) {
        guard let idx = allCards.firstIndex(where: { $0.id == cardID }) else { return }
        let newValue = !allCards[idx].isStarred
        allCards[idx].isStarred = newValue
        let delta = newValue ? 1 : -1
        metrics = StudySetMetrics(
            total: metrics.total,
            practiced: metrics.practiced,
            unpracticed: metrics.unpracticed,
            learning: metrics.learning,
            mastered: metrics.mastered,
            starred: max(0, metrics.starred + delta),
            photoCount: metrics.photoCount,
            coverFile: metrics.coverFile
        )
    }
}
