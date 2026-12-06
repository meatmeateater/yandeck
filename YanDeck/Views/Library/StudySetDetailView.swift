import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct StudySetDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var studySet: StudySet

    @State private var starredOnly = false
    @State private var showSetEditor = false
    @State private var showNewCardSheet = false
    @State private var showSmartGenerator = false
    @State private var showBatchOCR = false
    @State private var showBatchImport = false
    @State private var packageExportDoc: YanDeckBinaryDocument?
    @State private var showPackageExporter = false
    @State private var csvExportDoc: CSVTextDocument?
    @State private var showCSVExporter = false
    @State private var exportMessage: String?
    @State private var editingCard: Flashcard?
    @State private var activeStudyMode: StudyModeType?

    private var activeCards: [Flashcard] {
        starredOnly ? studySet.starredCards : studySet.sortedCards
    }

    private var writableCardsCount: Int {
        QuizEngine.filterWritableCards(activeCards.map(CardSnapshot.init)).count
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
                Menu {
                    Button {
                        showSetEditor = true
                    } label: {
                        Label("編輯學習集設定", systemImage: "slider.horizontal.3")
                    }
                    Button {
                        preparePackageExport()
                    } label: {
                        Label("匯出 .yandeck 完整檔（含照片/錄音）", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        csvExportDoc = CSVTextDocument(text: DeckPackageCodec.exportCSV(studySet: studySet))
                        showCSVExporter = true
                    } label: {
                        Label("匯出 CSV 純文字", systemImage: "tablecells")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                Menu {
                    Button {
                        showNewCardSheet = true
                    } label: {
                        Label("手動新增單字卡", systemImage: "square.and.pencil")
                    }
                    Button {
                        showBatchImport = true
                    } label: {
                        Label("批次貼上 CSV / 文字", systemImage: "doc.plaintext")
                    }
                    Button {
                        showBatchOCR = true
                    } label: {
                        Label("拍照 / 圖片 OCR 掃描建卡", systemImage: "text.viewfinder")
                    }
                    Button {
                        showSmartGenerator = true
                    } label: {
                        Label("貼上筆記智慧生卡", systemImage: "wand.and.stars")
                    }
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
        .sheet(isPresented: $showBatchImport) {
            BatchImportSheet(targetStudySet: studySet)
        }
        .fileExporter(
            isPresented: $showPackageExporter,
            document: packageExportDoc,
            contentType: .yanDeckPackage,
            defaultFilename: "\(studySet.title).yandeck"
        ) { result in
            if case .success = result {
                SyncService.markBackupExported()
                exportMessage = "已匯出完整 .yandeck 牌組檔！"
            }
        }
        .fileExporter(
            isPresented: $showCSVExporter,
            document: csvExportDoc,
            contentType: .commaSeparatedText,
            defaultFilename: "\(studySet.title).csv"
        ) { result in
            if case .success = result {
                exportMessage = "已匯出 CSV 純文字檔！"
            }
        }
        .alert("匯出通知", isPresented: Binding(
            get: { exportMessage != nil },
            set: { if !$0 { exportMessage = nil } }
        )) {
            Button("確定", role: .cancel) {}
        } message: {
            Text(exportMessage ?? "")
        }
        .sheet(isPresented: $showSmartGenerator) {
            SmartCardGeneratorSheet(studySet: studySet)
        }
        .sheet(isPresented: $showBatchOCR) {
            OCRScannerSheet(mode: .batchCreate { drafts in
                var nextOrder = (studySet.cards.map(\.sortOrder).max() ?? -1) + 1
                for draft in drafts {
                    let card = Flashcard(
                        term: draft.term,
                        definition: draft.definition,
                        notes: draft.notes,
                        sortOrder: nextOrder,
                        studySet: studySet
                    )
                    nextOrder += 1
                    modelContext.insert(card)
                    studySet.cards.append(card)
                }
                studySet.updatedAt = Date()
                try? modelContext.save()
            })
        }
        .sheet(item: $editingCard) { card in
            CardEditorSheet(studySet: studySet, existingCard: card)
        }
        .fullScreenCover(item: $activeStudyMode) { mode in
            switch mode {
            case .flashcards:
                FlashcardsStudyView(studySet: studySet, starredOnly: starredOnly)
            case .learn:
                LearnModeView(studySet: studySet, cards: activeCards)
            case .write:
                WriteModeView(studySet: studySet, cards: activeCards)
            case .match:
                MatchGameView(studySet: studySet, cards: activeCards)
            case .test:
                TestModeView(studySet: studySet, cards: activeCards)
            case .srs:
                SRSReviewView(targetStudySet: studySet, showDismissButton: true)
            }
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
            modeLauncherRow(
                title: "經典翻卡複習",
                subtitle: "3D 翻面 · 左右滑動分類 · 照片雙面支援",
                icon: "rectangle.portrait.on.rectangle.portrait.angled.fill",
                color: Color.accentColor,
                disabled: activeCards.isEmpty
            ) {
                activeStudyMode = .flashcards
            }

            modeLauncherRow(
                title: "間隔記憶排程 (SRS)",
                subtitle: "到期 \(studySet.dueCards().count) 張 · 依遺忘曲線自動排程",
                icon: "brain.head.profile",
                color: .purple,
                disabled: studySet.cards.isEmpty
            ) {
                activeStudyMode = .srs
            }

            modeLauncherRow(
                title: "選擇題模式 (Learn)",
                subtitle: activeCards.count < 2 ? "至少需要 2 張卡片" : "圖文四選一 · 錯題即時重練",
                icon: "checklist",
                color: .blue,
                disabled: activeCards.count < 2
            ) {
                activeStudyMode = .learn
            }

            modeLauncherRow(
                title: "拼寫輸入 (Write)",
                subtitle: writableCardsCount == 0 ? "需要含正面文字的卡片" : "打字拼寫檢查 · 支援寬鬆大小寫比對",
                icon: "keyboard",
                color: .teal,
                disabled: writableCardsCount == 0
            ) {
                activeStudyMode = .write
            }

            modeLauncherRow(
                title: "配對消除遊戲 (Match)",
                subtitle: activeCards.count < 2
                    ? "至少需要 2 張卡片"
                    : (studySet.bestMatchTime.map { String(format: "計時挑戰 · 最佳 %.1f 秒", $0) } ?? "限時點擊圖文配對消除"),
                icon: "square.grid.2x2.fill",
                color: .orange,
                disabled: activeCards.count < 2
            ) {
                activeStudyMode = .match
            }

            modeLauncherRow(
                title: "綜合小考 (Test)",
                subtitle: "是非 + 選擇 + 填充混合考卷與錯題標星",
                icon: "doc.text.magnifyingglass",
                color: .green,
                disabled: activeCards.isEmpty
            ) {
                activeStudyMode = .test
            }
        }
    }

    private func modeLauncherRow(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(disabled ? Color.gray.opacity(0.4) : color)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(disabled ? .secondary : .primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
        }
        .disabled(disabled)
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

    private func preparePackageExport() {
        do {
            let data = try DeckPackageCodec.exportPackage(studySet: studySet)
            packageExportDoc = YanDeckBinaryDocument(data: data)
            showPackageExporter = true
        } catch {
            exportMessage = "匯出失敗：\(error.localizedDescription)"
        }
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
