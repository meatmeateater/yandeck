import SwiftUI
import SwiftData
import UniformTypeIdentifiers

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

struct StudySetDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var studySet: StudySet

    @State private var selectedFilter: CardPracticeFilter = .all
    @State private var editMode: EditMode = .inactive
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
        let sorted = studySet.sortedCards
        switch selectedFilter {
        case .all:
            return sorted
        case .unpracticed:
            return sorted.filter { !$0.hasBeenPracticed }
        case .learning:
            return sorted.filter { $0.hasBeenPracticed && $0.mastery != .mastered }
        case .mastered:
            return sorted.filter { $0.mastery == .mastered }
        case .starred:
            return sorted.filter(\.isStarred)
        }
    }

    private var isReordering: Bool {
        editMode == .active
    }

    private var stats: StudySetMetrics {
        studySet.metrics
    }

    private func count(for filter: CardPracticeFilter) -> Int {
        switch filter {
        case .all: return stats.total
        case .unpracticed: return stats.unpracticed
        case .learning: return stats.learning
        case .mastered: return stats.mastered
        case .starred: return stats.starred
        }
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
        .environment(\.editMode, $editMode)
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
                    if selectedFilter == .all && studySet.cards.count > 1 {
                        Button {
                            withAnimation { editMode = isReordering ? .inactive : .active }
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
                FlashcardsStudyView(
                    studySet: studySet,
                    starredOnly: selectedFilter == .starred,
                    customCards: selectedFilter == .all ? nil : activeCards
                )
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
        let visibleTags = studySet.tags.filter { tag in
            guard let folderName = studySet.folder?.name else { return true }
            return !folderName.localizedCaseInsensitiveContains(tag.name)
        }

        return Section {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    if let folder = studySet.folder {
                        Label(folder.name, systemImage: folder.iconName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: folder.colorHex))
                    }
                    if !studySet.summary.isEmpty {
                        Text(studySet.summary)
                            .font(.subheadline)
                            .foregroundStyle(YanTheme.mutedInk)
                            .lineLimit(2)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    let currentStats = stats
                    YanPracticeProgressBar(
                        mastered: currentStats.mastered,
                        learning: currentStats.learning,
                        total: currentStats.total,
                        height: 8
                    )

                    HStack(spacing: 8) {
                        statusStatCell(filter: .unpracticed, count: currentStats.unpracticed)
                        statusStatCell(filter: .learning, count: currentStats.learning)
                        statusStatCell(filter: .mastered, count: currentStats.mastered)
                    }
                }

                if !visibleTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(visibleTags) { tag in
                                Text("#\(tag.name)")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: tag.colorHex).opacity(0.14))
                                    .foregroundStyle(Color(hex: tag.colorHex))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                VStack(spacing: 8) {
                    Button {
                        YanHaptics.selection()
                        activeStudyMode = .smartCoach
                    } label: {
                        Label("開始今日智慧練習", systemImage: "sparkles")
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(studySet.cards.isEmpty)

                    if selectedFilter != .all && !activeCards.isEmpty {
                        Button {
                            YanHaptics.selection()
                            activeStudyMode = .flashcards
                        } label: {
                            Label("只練「\(selectedFilter.title)」（\(activeCards.count) 張）", systemImage: "book.pages.fill")
                        }
                        .buttonStyle(YanSecondaryButtonStyle())
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private func statusStatCell(filter: CardPracticeFilter, count: Int) -> some View {
        let isSelected = selectedFilter == filter
        return Button {
            YanHaptics.selection()
            withAnimation(.easeInOut(duration: 0.18)) {
                selectedFilter = (selectedFilter == filter) ? .all : filter
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(filter.tintColor)
                        .frame(width: 7, height: 7)
                    Text(filter.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isSelected ? filter.tintColor : YanTheme.mutedInk)
                }
                Text("\(count)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(YanTheme.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? filter.tintColor.opacity(0.14) : YanTheme.softSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? filter.tintColor.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var modesBentoSection: some View {
        Section(selectedFilter == .all ? "學習與測驗模式" : "學習與測驗模式（套用「\(selectedFilter.title)」\(activeCards.count) 張）") {
            LazyVGrid(columns: bentoColumns, spacing: 10) {
                bentoModeCard(
                    title: "自由翻書",
                    subtitle: "左滑下張 · 右滑上張",
                    icon: "book.pages.fill",
                    color: YanTheme.brandRose,
                    disabled: activeCards.isEmpty
                ) {
                    activeStudyMode = .flashcards
                }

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
            }
            .padding(.vertical, 4)
            .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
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

    private var cardsFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CardPracticeFilter.allCases) { filter in
                    let isSelected = selectedFilter == filter
                    let itemCount = count(for: filter)
                    Button {
                        YanHaptics.selection()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedFilter = filter
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(filter.title)
                            Text("\(itemCount)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .opacity(isSelected ? 0.9 : 0.72)
                        }
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(isSelected ? filter.tintColor : YanTheme.cardSurface)
                        .foregroundStyle(isSelected ? .white : (filter == .all ? YanTheme.ink : filter.tintColor))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? Color.clear : YanTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var cardsSection: some View {
        Section {
            cardsFilterBar
                .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            if activeCards.isEmpty {
                VStack(spacing: 12) {
                    Text(emptyFilterMessage)
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.mutedInk)
                        .multilineTextAlignment(.center)
                    if selectedFilter == .all {
                        Button("新增第一張單字卡") {
                            showNewCardSheet = true
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    } else {
                        Button("查看全部卡片") {
                            withAnimation { selectedFilter = .all }
                        }
                        .buttonStyle(YanSecondaryButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .listRowBackground(YanTheme.cardSurface)
            } else {
                ForEach(activeCards) { card in
                    cardRow(card)
                }
                .onMove(perform: selectedFilter == .all ? moveCards : nil)
                .onDelete(perform: deleteCards)
                .listRowBackground(YanTheme.cardSurface)
            }
        } header: {
            HStack {
                Text(selectedFilter == .all
                     ? "卡片清單（\(activeCards.count)）"
                     : "\(selectedFilter.title)卡片（\(activeCards.count) / \(studySet.cards.count)）")
                Spacer()
                if isReordering {
                    Button("完成排序") {
                        withAnimation { editMode = .inactive }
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

    private var emptyFilterMessage: String {
        switch selectedFilter {
        case .all: return "還沒有任何單字卡"
        case .unpracticed: return "目前沒有「未練習」的單字，全部都已經練過了！"
        case .learning: return "目前沒有「練習中」的單字"
        case .mastered: return "尚未有標記為「已熟記」的單字"
        case .starred: return "沒有標記星號的卡片"
        }
    }

    private func cardRow(_ card: Flashcard) -> some View {
        let badgeColor = cardStatusColor(card)

        return HStack(alignment: .top, spacing: 12) {
            if let thumbFile = card.frontImageFile ?? card.backImageFile,
               let thumb = MediaStore.shared.loadThumbnail(fileName: thumbFile) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(card.term.isEmpty ? "（圖片卡片）" : card.term)
                    .font(.headline)
                    .foregroundStyle(YanTheme.ink)
                    .lineLimit(2)
                Text(card.definition.isEmpty ? "（圖片答案）" : card.definition)
                    .font(.subheadline)
                    .foregroundStyle(YanTheme.mutedInk)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(card.practiceStatusBadgeTitle)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.15))
                        .foregroundStyle(badgeColor)
                        .clipShape(Capsule())

                    Text(card.practiceTimestampLabel())
                        .font(.caption2)
                        .foregroundStyle(YanTheme.mutedInk)
                        .lineLimit(1)

                    if card.hasAnyImage {
                        Image(systemName: "photo")
                            .font(.caption2)
                            .foregroundStyle(YanTheme.mutedInk)
                            .accessibilityLabel("含照片")
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 0) {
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
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            editingCard = card
        }
    }

    private func cardStatusColor(_ card: Flashcard) -> Color {
        if card.mastery == .mastered {
            return YanTheme.berrySuccess
        } else if card.hasBeenPracticed {
            return YanTheme.apricotWarm
        } else {
            return YanTheme.mutedInk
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
