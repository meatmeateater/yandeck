import SwiftUI
import SwiftData

private enum HomeSheetRoute: String, Identifiable {
    case newSet
    case batchImport
    case folderTagManager
    case curatedCatalog

    var id: String { rawValue }
}

struct LibraryHomeView: View {
    @Environment(\.modelContext) private var modelContext

    @Binding var selectedTab: Int
    var dailySummary: DailyQueueResult? = nil

    @Query(sort: \StudySet.updatedAt, order: .reverse) private var studySets: [StudySet]
    @Query(sort: \Folder.createdAt) private var folders: [Folder]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var selectedFolderID: UUID?
    @State private var selectedTagID: UUID?
    @State private var activeSheet: HomeSheetRoute?
    @State private var showPackageImporter = false
    @State private var importResultMessage: String?
    @State private var setPendingDeletion: StudySet?
    @State private var navigationPath: [UUID] = []
    @State private var rowSummaries: [StudySetRowSummary] = []

    init(selectedTab: Binding<Int> = .constant(0), dailySummary: DailyQueueResult? = nil) {
        _selectedTab = selectedTab
        self.dailySummary = dailySummary
    }

    private var filteredRows: [StudySetRowSummary] {
        let source = rowSummaries.isEmpty && !studySets.isEmpty ? buildSortedSummaries() : rowSummaries
        return source.filter { row in
            let matchFolder = selectedFolderID == nil || row.folderID == selectedFolderID
            let matchTag = selectedTagID == nil || row.tagIDs.contains(selectedTagID!)
            return matchFolder && matchTag
        }
    }

    private var dueCount: Int {
        dailySummary?.combinedQueue.count ?? 0
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List {
                if dueCount > 0 {
                    Section {
                        Button {
                            YanHaptics.selection()
                            selectedTab = 1
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.badge.checkmark.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(YanTheme.apricotWarm)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("今日智慧練習：\(dueCount) 張")
                                        .font(.headline)
                                        .foregroundStyle(YanTheme.ink)
                                    if let summary = dailySummary {
                                        Text("到期複習 \(summary.dueReviews.count) · 新詞 \(summary.newCardsForToday.count)（每日上限 \(summary.dailyNewLimit)）")
                                            .font(.caption)
                                            .foregroundStyle(YanTheme.mutedInk)
                                    }
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(YanTheme.mutedInk)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }

                if !folders.isEmpty || !tags.isEmpty {
                    Section("分類篩選") {
                        filterChipsBar
                            .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                }

                Section {
                    if filteredRows.isEmpty {
                        VStack(spacing: 12) {
                            ContentUnavailableView(
                                "尚無符合的學習集",
                                systemImage: "rectangle.stack.badge.plus",
                                description: Text("點擊右上角「+」建立你的第一個圖片單字卡學習集，或匯入免費多益／醫學詞庫。")
                            )
                            Button {
                                activeSheet = .curatedCatalog
                            } label: {
                                Label("探索免費多益 / 醫學詞庫館", systemImage: "books.vertical.fill")
                            }
                            .buttonStyle(YanSecondaryButtonStyle())
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach(filteredRows) { row in
                            NavigationLink(value: row.id) {
                                studySetRow(row)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    YanHaptics.warning()
                                    setPendingDeletion = studySets.first(where: { $0.id == row.id })
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    Text("我的學習集（\(filteredRows.count)）")
                }
                .listRowBackground(YanTheme.cardSurface)
            }
            .yanPageBackground()
            .navigationTitle("研卡 YanDeck")
            .navigationDestination(for: UUID.self) { setID in
                if let target = resolveStudySet(id: setID) {
                    StudySetDetailView(studySet: target)
                } else {
                    ContentUnavailableView("找不到學習集", systemImage: "rectangle.stack.badge.minus")
                }
            }
            .onAppear {
                rebuildRowSummaries()
            }
            .onChange(of: studySets.count) { _, _ in
                rebuildRowSummaries()
            }
            .onReceive(NotificationCenter.default.publisher(for: .yanDeckDataDidChange)) { _ in
                rebuildRowSummaries()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        activeSheet = .folderTagManager
                    } label: {
                        Label("資料夾", systemImage: "folder.badge.gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            activeSheet = .curatedCatalog
                        } label: {
                            Label("免費多益 / 醫學詞庫館", systemImage: "books.vertical.fill")
                        }
                        Button {
                            activeSheet = .newSet
                        } label: {
                            Label("建立新學習集", systemImage: "plus.rectangle.on.folder")
                        }
                        Button {
                            activeSheet = .batchImport
                        } label: {
                            Label("批次匯入 CSV / 文字", systemImage: "doc.plaintext")
                        }
                        Button {
                            showPackageImporter = true
                        } label: {
                            Label("匯入 .yandeck 備份檔", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(YanTheme.brandRose)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
            .sheet(item: $activeSheet, onDismiss: {
                rebuildRowSummaries()
            }) { route in
                switch route {
                case .newSet:
                    StudySetEditorSheet { createdSet in
                        rebuildRowSummaries()
                        navigationPath.append(createdSet.id)
                    }
                case .batchImport:
                    BatchImportSheet(targetStudySet: nil)
                case .folderTagManager:
                    FolderTagManageSheet()
                case .curatedCatalog:
                    CuratedCatalogSheet()
                }
            }
            .confirmationDialog(
                "確定刪除學習集「\(setPendingDeletion?.title ?? "")」？",
                isPresented: Binding(
                    get: { setPendingDeletion != nil },
                    set: { if !$0 { setPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("刪除（共 \(setPendingDeletion?.cards.count ?? 0) 張卡片與照片）", role: .destructive) {
                    if let target = setPendingDeletion {
                        deleteStudySet(target)
                    }
                    setPendingDeletion = nil
                }
                Button("取消", role: .cancel) {
                    setPendingDeletion = nil
                }
            }
            .fileImporter(
                isPresented: $showPackageImporter,
                allowedContentTypes: [.yanDeckPackage, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        let imported = try DeckPackageCodec.importPackage(data, into: modelContext)
                        importResultMessage = "已成功匯入「\(imported.title)」（\(imported.cards.count) 張卡片）"
                    } catch {
                        importResultMessage = "匯入失敗：\(error.localizedDescription)"
                    }
                }
            }
            .alert("匯入結果", isPresented: Binding(
                get: { importResultMessage != nil },
                set: { if !$0 { importResultMessage = nil } }
            )) {
                Button("確定", role: .cancel) {}
            } message: {
                Text(importResultMessage ?? "")
            }
        }
    }

    private var filterChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(
                    title: "全部",
                    isSelected: selectedFolderID == nil && selectedTagID == nil,
                    color: YanTheme.brandRose
                ) {
                    selectedFolderID = nil
                    selectedTagID = nil
                }

                ForEach(folders) { folder in
                    filterChip(
                        title: folder.name,
                        systemImage: folder.iconName,
                        isSelected: selectedFolderID == folder.id,
                        color: Color(hex: folder.colorHex)
                    ) {
                        selectedFolderID = (selectedFolderID == folder.id) ? nil : folder.id
                    }
                }

                if !folders.isEmpty && !tags.isEmpty {
                    Divider()
                        .frame(height: 18)
                }

                ForEach(tags) { tag in
                    filterChip(
                        title: "#\(tag.name)",
                        isSelected: selectedTagID == tag.id,
                        color: Color(hex: tag.colorHex)
                    ) {
                        selectedTagID = (selectedTagID == tag.id) ? nil : tag.id
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private func filterChip(
        title: String,
        systemImage: String? = nil,
        isSelected: Bool,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            YanHaptics.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isSelected ? color : color.opacity(0.14))
            .foregroundStyle(isSelected ? .white : color)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func buildSortedSummaries() -> [StudySetRowSummary] {
        studySets
            .sorted { lhs, rhs in
                let lhsBuiltIn = lhs.title.hasPrefix("多益高頻 ")
                let rhsBuiltIn = rhs.title.hasPrefix("多益高頻 ")
                if lhsBuiltIn != rhsBuiltIn {
                    return !lhsBuiltIn
                }
                if lhsBuiltIn && rhsBuiltIn {
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
                return lhs.updatedAt > rhs.updatedAt
            }
            .map(StudySetRowSummary.init)
    }

    private func rebuildRowSummaries() {
        rowSummaries = buildSortedSummaries()
    }

    private func resolveStudySet(id: UUID) -> StudySet? {
        if let found = studySets.first(where: { $0.id == id }) {
            return found
        }
        let fetched = (try? modelContext.fetch(FetchDescriptor<StudySet>())) ?? []
        return fetched.first(where: { $0.id == id })
    }

    private func studySetRow(_ row: StudySetRowSummary) -> some View {
        let stats = row.metrics

        return HStack(alignment: .top, spacing: 12) {
            if let coverFile = stats.coverFile, let thumb = MediaStore.shared.loadThumbnail(fileName: coverFile) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(YanTheme.softSurface)
                    .frame(width: 52, height: 52)
                    .overlay {
                        Image(systemName: row.folderIcon ?? "rectangle.stack.fill")
                            .foregroundStyle(YanTheme.brandRose)
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Text(row.title)
                        .font(.headline)
                        .foregroundStyle(YanTheme.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("\(stats.total) 卡")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(YanTheme.softSurface)
                        .foregroundStyle(YanTheme.brandRose)
                        .clipShape(Capsule())
                        .fixedSize()
                }

                if !row.summary.isEmpty {
                    Text(row.summary)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let folderName = row.folderName,
                       let folderIcon = row.folderIcon,
                       let folderHex = row.folderColorHex {
                        HStack(spacing: 4) {
                            Image(systemName: folderIcon)
                                .font(.caption2)
                            Text(folderName)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color(hex: folderHex))
                    }

                    if stats.photoCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "photo")
                                .font(.caption2)
                            Text("\(stats.photoCount)")
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(YanTheme.mutedInk)
                        .fixedSize()
                    }

                    Spacer(minLength: 6)

                    if stats.total > 0 {
                        Text("已練 \(stats.practiced)/\(stats.total)")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(stats.practiced > 0 ? YanTheme.ink : YanTheme.mutedInk)
                            .fixedSize()
                    }
                }

                if stats.total > 0 {
                    YanPracticeProgressBar(
                        mastered: stats.mastered,
                        learning: stats.learning,
                        total: stats.total,
                        height: 6
                    )
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func deleteStudySet(_ set: StudySet) {
        for file in set.allReferencedMediaFiles {
            MediaStore.shared.deleteMedia(fileName: file)
        }
        modelContext.delete(set)
        try? modelContext.save()
        rebuildRowSummaries()
        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
    }
}
