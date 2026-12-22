import SwiftUI
import SwiftData
import UniformTypeIdentifiers

private enum DetailSheetRoute: Identifiable {
    case editSet
    case newCard
    case editCard(UUID)
    case batchImport
    case smartGenerator
    case batchOCR

    var id: String {
        switch self {
        case .editSet: return "editSet"
        case .newCard: return "newCard"
        case .editCard(let id): return "editCard-\(id.uuidString)"
        case .batchImport: return "batchImport"
        case .smartGenerator: return "smartGenerator"
        case .batchOCR: return "batchOCR"
        }
    }
}

struct StudySetDetailView: View {
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet

    @State private var snapshot: StudySetViewSnapshot
    @State private var selectedFilter: CardPracticeFilter = .all
    @State private var editMode: EditMode = .inactive
    @State private var activeSheet: DetailSheetRoute?
    @State private var activeStudyMode: StudyModeType?

    @State private var packageExportDoc: YanDeckBinaryDocument?
    @State private var showPackageExporter = false
    @State private var csvExportDoc: CSVTextDocument?
    @State private var showCSVExporter = false
    @State private var exportMessage: String?

    init(studySet: StudySet) {
        self.studySet = studySet
        _snapshot = State(initialValue: StudySetViewSnapshot(studySet: studySet))
    }

    private var activeCardItems: [CardDisplayItem] {
        snapshot.filteredCards(for: selectedFilter)
    }

    private var isReordering: Bool {
        editMode == .active
    }

    private func count(for filter: CardPracticeFilter) -> Int {
        switch filter {
        case .all: return snapshot.metrics.total
        case .unpracticed: return snapshot.metrics.unpracticed
        case .learning: return snapshot.metrics.learning
        case .mastered: return snapshot.metrics.mastered
        case .starred: return snapshot.metrics.starred
        }
    }

    private let bentoColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        let filteredItems = activeCardItems
        let writableCount = snapshot.writableCount(for: filteredItems)

        List {
            headerSection(activeItems: filteredItems)
            modesBentoSection(activeItems: filteredItems, writableCount: writableCount)
            cardsSection(activeItems: filteredItems)
        }
        .yanPageBackground()
        .environment(\.editMode, $editMode)
        .navigationTitle(snapshot.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button {
                        activeSheet = .newCard
                    } label: {
                        Label("手動新增單字卡", systemImage: "square.and.pencil")
                    }
                    Button {
                        activeSheet = .batchImport
                    } label: {
                        Label("批次貼上 CSV / 文字", systemImage: "doc.plaintext")
                    }
                    Button {
                        activeSheet = .batchOCR
                    } label: {
                        Label("拍照 / 圖片 OCR 掃描建卡", systemImage: "text.viewfinder")
                    }
                    Button {
                        activeSheet = .smartGenerator
                    } label: {
                        Label("貼上筆記智慧生卡", systemImage: "wand.and.stars")
                    }
                } label: {
                    Image(systemName: "plus")
                        .frame(minWidth: 44, minHeight: 44)
                }

                Menu {
                    Button {
                        activeSheet = .editSet
                    } label: {
                        Label("編輯學習集設定", systemImage: "slider.horizontal.3")
                    }
                    if selectedFilter == .all && snapshot.metrics.total > 1 {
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
        .background(exportModifiersHost)
        .sheet(item: $activeSheet, onDismiss: {
            refreshSnapshot()
        }) { route in
            sheetContent(for: route)
        }
        .fullScreenCover(item: $activeStudyMode) { mode in
            studyModeDestination(for: mode, activeItems: filteredItems)
        }
        .onReceive(NotificationCenter.default.publisher(for: .yanDeckDataDidChange)) { _ in
            refreshSnapshot()
        }
    }

    @ViewBuilder
    private var exportModifiersHost: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .fileExporter(
                isPresented: $showPackageExporter,
                document: packageExportDoc,
                contentType: .yanDeckPackage,
                defaultFilename: "\(snapshot.title).yandeck"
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
                defaultFilename: "\(snapshot.title).csv"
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
    }

    @ViewBuilder
    private func sheetContent(for route: DetailSheetRoute) -> some View {
        switch route {
        case .editSet:
            StudySetEditorSheet(existingSet: studySet)
        case .newCard:
            CardEditorSheet(studySet: studySet)
        case .editCard(let cardID):
            if let card = studySet.cards.first(where: { $0.id == cardID }) {
                CardEditorSheet(studySet: studySet, existingCard: card)
            } else {
                CardEditorSheet(studySet: studySet)
            }
        case .batchImport:
            BatchImportSheet(targetStudySet: studySet)
        case .smartGenerator:
            SmartCardGeneratorSheet(studySet: studySet)
        case .batchOCR:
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
                WidgetSnapshotStore.refreshSnapshot(context: modelContext)
            })
        }
    }

    @ViewBuilder
    private func studyModeDestination(for mode: StudyModeType, activeItems: [CardDisplayItem]) -> some View {
        switch mode {
        case .flashcards:
            FlashcardsStudyView(
                studySet: studySet,
                starredOnly: selectedFilter == .starred,
                prebuiltItems: activeItems
            )
        case .learn:
            LearnModeView(studySet: studySet, cards: resolveCards(for: activeItems))
        case .write:
            WriteModeView(studySet: studySet, cards: resolveCards(for: activeItems))
        case .match:
            MatchGameView(studySet: studySet, cards: resolveCards(for: activeItems))
        case .test:
            TestModeView(studySet: studySet, cards: resolveCards(for: activeItems))
        case .srs:
            SRSReviewView(targetStudySet: studySet, showDismissButton: true)
        case .smartCoach:
            SmartCoachSessionView(targetStudySet: studySet, showDismissButton: true)
        }
    }

    private func resolveCards(for items: [CardDisplayItem]) -> [Flashcard] {
        let lookup = Dictionary(uniqueKeysWithValues: studySet.cards.map { ($0.id, $0) })
        return items.compactMap { lookup[$0.id] }
    }

    private func headerSection(activeItems: [CardDisplayItem]) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    if let folderName = snapshot.folderName,
                       let folderIcon = snapshot.folderIcon,
                       let folderHex = snapshot.folderColorHex {
                        Label(folderName, systemImage: folderIcon)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: folderHex))
                    }
                    if !snapshot.summary.isEmpty {
                        Text(snapshot.summary)
                            .font(.subheadline)
                            .foregroundStyle(YanTheme.mutedInk)
                            .lineLimit(2)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    YanPracticeProgressBar(
                        mastered: snapshot.metrics.mastered,
                        learning: snapshot.metrics.learning,
                        total: snapshot.metrics.total,
                        height: 8
                    )

                    HStack(spacing: 8) {
                        statusStatCell(filter: .unpracticed, count: snapshot.metrics.unpracticed)
                        statusStatCell(filter: .learning, count: snapshot.metrics.learning)
                        statusStatCell(filter: .mastered, count: snapshot.metrics.mastered)
                    }
                }

                if !snapshot.visibleTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(snapshot.visibleTags) { tag in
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
                    .disabled(snapshot.metrics.total == 0)

                    if selectedFilter != .all && !activeItems.isEmpty {
                        Button {
                            YanHaptics.selection()
                            activeStudyMode = .flashcards
                        } label: {
                            Label("只練「\(selectedFilter.title)」（\(activeItems.count) 張）", systemImage: "book.pages.fill")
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
            withAnimation(.easeInOut(duration: 0.16)) {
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

    private func modesBentoSection(activeItems: [CardDisplayItem], writableCount: Int) -> some View {
        Section(selectedFilter == .all ? "學習與測驗模式" : "學習與測驗模式（套用「\(selectedFilter.title)」\(activeItems.count) 張）") {
            LazyVGrid(columns: bentoColumns, spacing: 10) {
                bentoModeCard(
                    title: "自由翻書",
                    subtitle: "左滑下張 · 右滑上張",
                    icon: "book.pages.fill",
                    color: YanTheme.brandRose,
                    disabled: activeItems.isEmpty
                ) {
                    activeStudyMode = .flashcards
                }

                bentoModeCard(
                    title: "FSRS 記憶",
                    subtitle: "到期 \(snapshot.dueCount) 張",
                    icon: "brain.head.profile",
                    color: YanTheme.mauveAccent,
                    disabled: snapshot.metrics.total == 0
                ) {
                    activeStudyMode = .srs
                }

                bentoModeCard(
                    title: "選擇題",
                    subtitle: activeItems.count < 2 ? "需 ≥ 2 張卡" : "圖文四選一",
                    icon: "checklist",
                    color: YanTheme.lavenderSlate,
                    disabled: activeItems.count < 2
                ) {
                    activeStudyMode = .learn
                }

                bentoModeCard(
                    title: "拼寫輸入",
                    subtitle: writableCount == 0 ? "需含文字卡" : "打字拼寫練習",
                    icon: "keyboard",
                    color: YanTheme.berrySuccess,
                    disabled: writableCount == 0
                ) {
                    activeStudyMode = .write
                }

                bentoModeCard(
                    title: "配對消除",
                    subtitle: activeItems.count < 2
                        ? "需 ≥ 2 張卡"
                        : (snapshot.bestMatchTime.map { String(format: "最佳 %.1f 秒", $0) } ?? "限時圖文配對"),
                    icon: "square.grid.2x2.fill",
                    color: YanTheme.apricotWarm,
                    disabled: activeItems.count < 2
                ) {
                    activeStudyMode = .match
                }

                bentoModeCard(
                    title: "綜合小考",
                    subtitle: "混合測驗批改",
                    icon: "doc.text.magnifyingglass",
                    color: YanTheme.champagneGold,
                    disabled: activeItems.isEmpty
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
                        withAnimation(.easeInOut(duration: 0.16)) {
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

    private func cardsSection(activeItems: [CardDisplayItem]) -> some View {
        Section {
            cardsFilterBar
                .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            if activeItems.isEmpty {
                VStack(spacing: 12) {
                    Text(emptyFilterMessage)
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.mutedInk)
                        .multilineTextAlignment(.center)
                    if selectedFilter == .all {
                        Button("新增第一張單字卡") {
                            activeSheet = .newCard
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
                ForEach(activeItems) { item in
                    StudyCardRowView(
                        item: item,
                        onSpeak: {
                            YanHaptics.selection()
                            SpeechService.shared.speak(item.term, languageCode: snapshot.frontLang)
                        },
                        onToggleStar: {
                            toggleStar(cardID: item.id)
                        },
                        onTap: {
                            activeSheet = .editCard(item.id)
                        }
                    )
                    .equatable()
                }
                .onMove(perform: selectedFilter == .all ? moveCards : nil)
                .onDelete { offsets in
                    deleteCards(at: offsets, from: activeItems)
                }
                .listRowBackground(YanTheme.cardSurface)
            }
        } header: {
            HStack {
                Text(selectedFilter == .all
                     ? "卡片清單（\(activeItems.count)）"
                     : "\(selectedFilter.title)卡片（\(activeItems.count) / \(snapshot.metrics.total)）")
                Spacer()
                if isReordering {
                    Button("完成排序") {
                        withAnimation { editMode = .inactive }
                    }
                    .font(.caption.weight(.semibold))
                } else {
                    Button("+ 新增") {
                        activeSheet = .newCard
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

    private func refreshSnapshot() {
        snapshot = StudySetViewSnapshot(studySet: studySet)
    }

    private func toggleStar(cardID: UUID) {
        YanHaptics.selection()
        snapshot.toggleStar(cardID: cardID)
        if let card = studySet.cards.first(where: { $0.id == cardID }) {
            card.isStarred.toggle()
            try? modelContext.save()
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
        refreshSnapshot()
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

    private func deleteCards(at offsets: IndexSet, from activeItems: [CardDisplayItem]) {
        let targetIDs = Set(offsets.map { activeItems[$0].id })
        let targets = studySet.cards.filter { targetIDs.contains($0.id) }
        for card in targets {
            for file in card.referencedMediaFiles {
                MediaStore.shared.deleteMedia(fileName: file)
            }
            modelContext.delete(card)
        }
        studySet.updatedAt = Date()
        try? modelContext.save()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
        refreshSnapshot()
    }
}

private struct StudyCardRowView: View, Equatable {
    let item: CardDisplayItem
    let onSpeak: () -> Void
    let onToggleStar: () -> Void
    let onTap: () -> Void

    static func == (lhs: StudyCardRowView, rhs: StudyCardRowView) -> Bool {
        lhs.item == rhs.item
    }

    private var badgeColor: Color {
        if item.mastery == .mastered {
            return YanTheme.berrySuccess
        } else if item.hasBeenPracticed {
            return YanTheme.apricotWarm
        } else {
            return YanTheme.mutedInk
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let thumbFile = item.frontImageFile ?? item.backImageFile,
               let thumb = MediaStore.shared.loadThumbnail(fileName: thumbFile) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(item.term.isEmpty ? "（圖片卡片）" : item.term)
                    .font(.headline)
                    .foregroundStyle(YanTheme.ink)
                    .lineLimit(2)
                Text(item.definition.isEmpty ? "（圖片答案）" : item.definition)
                    .font(.subheadline)
                    .foregroundStyle(YanTheme.mutedInk)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    Text(item.statusBadgeTitle)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.15))
                        .foregroundStyle(badgeColor)
                        .clipShape(Capsule())

                    Text(item.timestampLabel)
                        .font(.caption2)
                        .foregroundStyle(YanTheme.mutedInk)
                        .lineLimit(1)

                    if item.hasAnyImage {
                        Image(systemName: "photo")
                            .font(.caption2)
                            .foregroundStyle(YanTheme.mutedInk)
                            .accessibilityLabel("含照片")
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 0) {
                if !item.term.isEmpty {
                    YanHitIconButton(action: onSpeak) {
                        Image(systemName: "speaker.wave.2")
                            .font(.subheadline)
                            .foregroundStyle(YanTheme.brandRose)
                    }
                    .accessibilityLabel("朗讀單字")
                }

                YanHitIconButton(action: onToggleStar) {
                    Image(systemName: item.isStarred ? "star.fill" : "star")
                        .foregroundStyle(item.isStarred ? YanTheme.champagneGold : YanTheme.mutedInk)
                }
                .accessibilityLabel(item.isStarred ? "取消星號" : "加入星號")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}
