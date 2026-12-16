import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct StudySetDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var studySet: StudySet

    @State private var starredOnly = false
    @State private var isReordering = false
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

    private let bentoColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        List {
            headerSection
            modesBentoSection
            cardsSection
        }
        .yanPageBackground()
        .environment(\.editMode, .constant(isReordering ? .active : .inactive))
        .navigationTitle(studySet.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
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
                        .frame(minWidth: 44, minHeight: 44)
                }

                Menu {
                    Button {
                        showSetEditor = true
                    } label: {
                        Label("編輯學習集設定", systemImage: "slider.horizontal.3")
                    }
                    if !starredOnly && studySet.cards.count > 1 {
                        Button {
                            withAnimation { isReordering.toggle() }
                        } label: {
                            Label(isReordering ? "完成卡片排序" : "調整卡片順序", systemImage: "arrow.up.arrow.down")
                        }
                    }
                    Divider()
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
                        .frame(minWidth: 44, minHeight: 44)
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
                    let morph = MedicalMorphologyAnalyzer.analyze(draft.term)?.formattedSummary ?? ""
                    let card = Flashcard(
                        term: draft.term,
                        definition: draft.definition,
                        notes: draft.notes,
                        sortOrder: nextOrder,
                        phoneticOrMorphology: morph,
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
            case .smartCoach:
                SmartCoachSessionView(targetStudySet: studySet, showDismissButton: true)
            }
        }
    }

    private var headerSection: some View {
        let progress = studySet.cards.isEmpty ? 0.0 : Double(studySet.masteredCount) / Double(studySet.cards.count)

        return Section {
            VStack(alignment: .leading, spacing: 12) {
                if !studySet.summary.isEmpty {
                    Text(studySet.summary)
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.mutedInk)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        Label("\(studySet.cards.count) 張卡片", systemImage: "rectangle.stack")
                            .foregroundStyle(YanTheme.ink)
                        Label("已熟記 \(studySet.masteredCount)", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(YanTheme.berrySuccess)
                        if let folder = studySet.folder {
                            Label(folder.name, systemImage: folder.iconName)
                                .foregroundStyle(Color(hex: folder.colorHex))
                                .lineLimit(1)
                        }
                    }
                    .font(.caption.weight(.medium))

                    if !studySet.cards.isEmpty {
                        ProgressView(value: progress)
                            .tint(YanTheme.berrySuccess)
                    }
                }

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

                HStack(spacing: 10) {
                    Button {
                        YanHaptics.selection()
                        activeStudyMode = .smartCoach
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                            Text("今日智慧練習")
                        }
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(studySet.cards.isEmpty)

                    Button {
                        YanHaptics.selection()
                        activeStudyMode = .flashcards
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "book.pages.fill")
                            Text("自由翻書")
                        }
                    }
                    .buttonStyle(YanSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(activeCards.isEmpty)
                }
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var modesBentoSection: some View {
        Section("更多記憶與測驗模式") {
            LazyVGrid(columns: bentoColumns, spacing: 10) {
                bentoModeCard(
                    title: "FSRS 記憶",
                    subtitle: "到期 \(FSRSEngine.buildDailyQueue(from: studySet.sortedCards).combinedQueue.count) 張",
                    icon: "brain.head.profile",
                    color: YanTheme.mauveAccent,
                    disabled: studySet.cards.isEmpty
                ) {
                    activeStudyMode = .srs
                }

                bentoModeCard(
                    title: "選擇題",
                    subtitle: activeCards.count < 2 ? "需 ≥ 2 張卡" : "圖文四選一",
                    icon: "checklist",
                    color: YanTheme.lavenderSlate,
                    disabled: activeCards.count < 2
                ) {
                    activeStudyMode = .learn
                }

                bentoModeCard(
                    title: "拼寫輸入",
                    subtitle: writableCardsCount == 0 ? "需含文字卡" : "打字拼寫練習",
                    icon: "keyboard",
                    color: YanTheme.berrySuccess,
                    disabled: writableCardsCount == 0
                ) {
                    activeStudyMode = .write
                }

                bentoModeCard(
                    title: "配對消除",
                    subtitle: activeCards.count < 2
                        ? "需 ≥ 2 張卡"
                        : (studySet.bestMatchTime.map { String(format: "最佳 %.1f 秒", $0) } ?? "限時圖文配對"),
                    icon: "square.grid.2x2.fill",
                    color: YanTheme.apricotWarm,
                    disabled: activeCards.count < 2
                ) {
                    activeStudyMode = .match
                }

                bentoModeCard(
                    title: "綜合小考",
                    subtitle: "混合測驗批改",
                    icon: "doc.text.magnifyingglass",
                    color: YanTheme.champagneGold,
                    disabled: activeCards.isEmpty
                ) {
                    activeStudyMode = .test
                }

                bentoModeCard(
                    title: "經典翻卡",
                    subtitle: "左滑下張 · 右滑上張",
                    icon: "rectangle.portrait.on.rectangle.portrait.angled.fill",
                    color: YanTheme.brandRose,
                    disabled: activeCards.isEmpty
                ) {
                    activeStudyMode = .flashcards
                }
            }
            .padding(.vertical, 4)
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            .listRowBackground(Color.clear)
        }
    }

    private func bentoModeCard(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            YanHaptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(disabled ? YanTheme.mutedInk.opacity(0.35) : color)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YanTheme.mutedInk)
                }

                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(disabled ? YanTheme.mutedInk : YanTheme.ink)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(YanTheme.mutedInk)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(YanTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(YanTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.65 : 1)
    }

    private var cardsSection: some View {
        Section {
            if activeCards.isEmpty {
                VStack(spacing: 12) {
                    Text(starredOnly ? "沒有標記星號的卡片" : "還沒有任何單字卡")
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.mutedInk)
                    Button("新增第一張單字卡") {
                        showNewCardSheet = true
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .listRowBackground(YanTheme.cardSurface)
            } else {
                ForEach(activeCards) { card in
                    cardRow(card)
                }
                .onMove(perform: starredOnly ? nil : moveCards)
                .onDelete(perform: deleteCards)
                .listRowBackground(YanTheme.cardSurface)
            }
        } header: {
            HStack {
                Text("卡片清單（\(activeCards.count)）")
                Spacer()
                if isReordering {
                    Button("完成排序") {
                        withAnimation { isReordering = false }
                    }
                    .font(.caption.weight(.semibold))
                } else {
                    Button("+ 新增") {
                        showNewCardSheet = true
                    }
                    .font(.caption.weight(.semibold))
                }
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
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(card.term.isEmpty ? "（圖片卡片）" : card.term)
                    .font(.headline)
                    .foregroundStyle(YanTheme.ink)
                    .lineLimit(2)
                Text(card.definition.isEmpty ? "（圖片答案）" : card.definition)
                    .font(.subheadline)
                    .foregroundStyle(YanTheme.mutedInk)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(card.mastery.title)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(masteryColor(card.mastery).opacity(0.16))
                        .foregroundStyle(masteryColor(card.mastery))
                        .clipShape(Capsule())

                    if card.hasAnyImage {
                        Label("照片", systemImage: "photo")
                            .font(.caption2)
                            .foregroundStyle(YanTheme.mutedInk)
                    }
                }
            }

            Spacer()

            if !card.term.isEmpty {
                YanHitIconButton {
                    YanHaptics.selection()
                    SpeechService.shared.speak(card.term, languageCode: studySet.frontLang)
                } label: {
                    Image(systemName: "speaker.wave.2")
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.brandRose)
                }
                .accessibilityLabel("朗讀單字")
            }

            YanHitIconButton {
                YanHaptics.selection()
                card.isStarred.toggle()
                try? modelContext.save()
            } label: {
                Image(systemName: card.isStarred ? "star.fill" : "star")
                    .foregroundStyle(card.isStarred ? YanTheme.champagneGold : YanTheme.mutedInk)
            }
            .accessibilityLabel(card.isStarred ? "取消星號" : "加入星號")
        }
        .contentShape(Rectangle())
        .onTapGesture {
            editingCard = card
        }
    }

    private func masteryColor(_ mastery: MasteryLevel) -> Color {
        switch mastery {
        case .unlearned: return YanTheme.mutedInk
        case .learning: return YanTheme.apricotWarm
        case .mastered: return YanTheme.berrySuccess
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
