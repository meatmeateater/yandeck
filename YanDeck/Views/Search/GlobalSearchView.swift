import SwiftUI
import SwiftData

struct GlobalSearchView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var queryText = ""
    @State private var matchingSets: [StudySet] = []
    @State private var matchingCards: [Flashcard] = []

    private var trimmedQuery: String {
        queryText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Group {
                if trimmedQuery.isEmpty {
                    ContentUnavailableView(
                        "全域搜尋",
                        systemImage: "magnifyingglass",
                        description: Text("輸入單字、解釋、筆記或學習集標籤，即時跨所有卡片庫查找。")
                    )
                } else if matchingSets.isEmpty && matchingCards.isEmpty {
                    ContentUnavailableView.search(text: trimmedQuery)
                } else {
                    List {
                        if !matchingSets.isEmpty {
                            Section("學習集（\(matchingSets.count)）") {
                                ForEach(matchingSets) { set in
                                    NavigationLink {
                                        StudySetDetailView(studySet: set)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(set.title)
                                                .font(.headline)
                                                .foregroundStyle(YanTheme.ink)
                                            Text("\(set.cards.count) 張卡片")
                                                .font(.caption)
                                                .foregroundStyle(YanTheme.mutedInk)
                                        }
                                    }
                                }
                            }
                            .listRowBackground(YanTheme.cardSurface)
                        }

                        if !matchingCards.isEmpty {
                            Section("單字卡（\(matchingCards.count)）") {
                                ForEach(matchingCards) { card in
                                    if let parentSet = card.studySet {
                                        NavigationLink {
                                            StudySetDetailView(studySet: parentSet)
                                        } label: {
                                            cardSearchRow(card: card, setTitle: parentSet.title)
                                        }
                                    }
                                }
                            }
                            .listRowBackground(YanTheme.cardSurface)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(YanTheme.canvasGradient.ignoresSafeArea())
            .navigationTitle("搜尋")
            .searchable(text: $queryText, prompt: "搜尋單字、解釋、筆記或標籤")
            .task(id: trimmedQuery) {
                let q = trimmedQuery
                guard !q.isEmpty else {
                    matchingSets = []
                    matchingCards = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }

                let allSets = (try? modelContext.fetch(FetchDescriptor<StudySet>(sortBy: [SortDescriptor(\StudySet.updatedAt, order: .reverse)]))) ?? []
                let allCards = (try? modelContext.fetch(FetchDescriptor<Flashcard>(sortBy: [SortDescriptor(\Flashcard.createdAt, order: .reverse)]))) ?? []

                matchingSets = allSets.filter { set in
                    set.title.localizedCaseInsensitiveContains(q) ||
                    set.summary.localizedCaseInsensitiveContains(q) ||
                    set.tags.contains(where: { $0.name.localizedCaseInsensitiveContains(q) })
                }
                matchingCards = allCards.filter { card in
                    card.term.localizedCaseInsensitiveContains(q) ||
                    card.definition.localizedCaseInsensitiveContains(q) ||
                    card.notes.localizedCaseInsensitiveContains(q)
                }
            }
        }
    }

    private func cardSearchRow(card: Flashcard, setTitle: String) -> some View {
        HStack(spacing: 10) {
            if let file = card.frontImageFile ?? card.backImageFile,
               let thumb = MediaStore.shared.loadThumbnail(fileName: file) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(card.term.isEmpty ? "（圖片卡片）" : card.term)
                    .font(.headline)
                    .foregroundStyle(YanTheme.ink)
                Text(card.definition)
                    .font(.subheadline)
                    .foregroundStyle(YanTheme.mutedInk)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    let badgeColor: Color = {
                        if card.mastery == .mastered { return YanTheme.berrySuccess }
                        if card.hasBeenPracticed { return YanTheme.apricotWarm }
                        return YanTheme.mutedInk
                    }()
                    Text(card.practiceStatusBadgeTitle)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.14))
                        .foregroundStyle(badgeColor)
                        .clipShape(Capsule())

                    Text(card.practiceTimestampLabel())
                        .font(.caption2)
                        .foregroundStyle(YanTheme.mutedInk)

                    Text("· \(setTitle)")
                        .font(.caption2)
                        .foregroundStyle(YanTheme.brandRose)
                        .lineLimit(1)
                }
            }
        }
    }
}
