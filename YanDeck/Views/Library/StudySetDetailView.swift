import SwiftUI
import SwiftData

struct StudySetDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var studySet: StudySet

    @State private var starredOnly = false
    @State private var showSetEditor = false
    @State private var showNewCardSheet = false
    @State private var editingCard: Flashcard?
    @State private var showFlashcardsMode = false

    private var activeCards: [Flashcard] {
        starredOnly ? studySet.starredCards : studySet.sortedCards
    }

    var body: some View {
        List {
            headerSection
            modesSection
            cardsSection
        }
        .navigationTitle(studySet.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button {
                    showSetEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                Button {
                    showNewCardSheet = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showSetEditor) {
            StudySetEditorSheet(existingSet: studySet)
        }
        .sheet(isPresented: $showNewCardSheet) {
            CardEditorSheet(studySet: studySet)
        }
        .sheet(item: $editingCard) { card in
            CardEditorSheet(studySet: studySet, existingCard: card)
        }
        .fullScreenCover(isPresented: $showFlashcardsMode) {
            FlashcardsStudyView(studySet: studySet, starredOnly: starredOnly)
        }
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                if !studySet.summary.isEmpty {
                    Text(studySet.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    Label("\(studySet.cards.count) 張卡片", systemImage: "rectangle.stack")
                    Label("已熟記 \(studySet.masteredCount)", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    if let folder = studySet.folder {
                        Label(folder.name, systemImage: folder.iconName)
                            .foregroundStyle(Color(hex: folder.colorHex))
                    }
                }
                .font(.caption.weight(.medium))

                if !studySet.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(studySet.tags) { tag in
                                Text("#\(tag.name)")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: tag.colorHex).opacity(0.16))
                                    .foregroundStyle(Color(hex: tag.colorHex))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                Toggle("只練習星號重點卡片（\(studySet.starredCards.count) 張）", isOn: $starredOnly)
                    .font(.subheadline)
            }
            .padding(.vertical, 4)
        }
    }

    private var modesSection: some View {
        Section("學習與測驗模式") {
            Button {
                showFlashcardsMode = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "rectangle.portrait.on.rectangle.portrait.angled.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("經典翻卡複習")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("3D 翻面 · 左右滑動分類 · 照片雙面支援")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                }
            }
            .disabled(activeCards.isEmpty)
        }
    }

    private var cardsSection: some View {
        Section {
            if activeCards.isEmpty {
                VStack(spacing: 10) {
                    Text(starredOnly ? "沒有標記星號的卡片" : "還沒有任何單字卡")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("新增第一張單字卡") {
                        showNewCardSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                ForEach(activeCards) { card in
                    cardRow(card)
                }
                .onMove(perform: starredOnly ? nil : moveCards)
                .onDelete(perform: deleteCards)
            }
        } header: {
            HStack {
                Text("卡片清單（\(activeCards.count)）")
                Spacer()
                Button("+ 新增") {
                    showNewCardSheet = true
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    private func cardRow(_ card: Flashcard) -> some View {
        HStack(spacing: 12) {
            if let thumbFile = card.frontImageFile ?? card.backImageFile,
               let thumb = MediaStore.shared.loadThumbnail(fileName: thumbFile) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(card.term.isEmpty ? "（圖片卡片）" : card.term)
                    .font(.headline)
                    .lineLimit(2)
                Text(card.definition.isEmpty ? "（圖片答案）" : card.definition)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(card.mastery.title)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(masteryColor(card.mastery).opacity(0.15))
                        .foregroundStyle(masteryColor(card.mastery))
                        .clipShape(Capsule())

                    if card.hasAnyImage {
                        Image(systemName: "photo")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Button {
                card.isStarred.toggle()
                try? modelContext.save()
            } label: {
                Image(systemName: card.isStarred ? "star.fill" : "star")
                    .foregroundStyle(card.isStarred ? .yellow : .secondary)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            editingCard = card
        }
    }

    private func masteryColor(_ mastery: MasteryLevel) -> Color {
        switch mastery {
        case .unlearned: return .secondary
        case .learning: return .orange
        case .mastered: return .green
        }
    }

    private func moveCards(from source: IndexSet, to destination: Int) {
        var ordered = studySet.sortedCards
        ordered.move(fromOffsets: source, toOffset: destination)
        for (idx, card) in ordered.enumerated() {
            card.sortOrder = idx
        }
        studySet.updatedAt = Date()
        try? modelContext.save()
    }

    private func deleteCards(at offsets: IndexSet) {
        let targets = offsets.map { activeCards[$0] }
        for card in targets {
            for file in card.referencedMediaFiles {
                MediaStore.shared.deleteMedia(fileName: file)
            }
            modelContext.delete(card)
        }
        studySet.updatedAt = Date()
        try? modelContext.save()
    }
}
