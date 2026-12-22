import SwiftUI
import SwiftData

struct LibraryHomeView: View {
    @Environment(\.modelContext) private var modelContext

    @Binding var selectedTab: Int

    @Query(sort: \StudySet.updatedAt, order: .reverse) private var studySets: [StudySet]
    @Query(sort: \Folder.createdAt) private var folders: [Folder]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var selectedFolderID: UUID?
    @State private var selectedTagID: UUID?
    @State private var showNewSetSheet = false
    @State private var showBatchImport = false
    @State private var showPackageImporter = false
    @State private var importResultMessage: String?
    @State private var showFolderTagManager = false
    @State private var showCuratedCatalog = false
    @State private var setPendingDeletion: StudySet?
    @State private var navigationPath: [StudySet] = []

    init(selectedTab: Binding<Int> = .constant(0)) {
        _selectedTab = selectedTab
    }

    private var filteredSets: [StudySet] {
        let matched = studySets.filter { set in
            let matchFolder = selectedFolderID == nil || set.folder?.id == selectedFolderID
            let matchTag = selectedTagID == nil || set.tags.contains(where: { $0.id == selectedTagID })
            return matchFolder && matchTag
        }
        return matched.sorted { lhs, rhs in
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
    }

    private var dailyQueue: DailyQueueResult {
        let all = studySets.flatMap(\.cards)
        return FSRSEngine.buildDailyQueue(from: all)
    }

    private var dueCount: Int {
        dailyQueue.combinedQueue.count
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
                                    Text("到期複習 \(dailyQueue.dueReviews.count) · 新詞 \(dailyQueue.newCardsForToday.count)（每日上限 \(dailyQueue.dailyNewLimit)）")
                                        .font(.caption)
                                        .foregroundStyle(YanTheme.mutedInk)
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
                    if filteredSets.isEmpty {
                        VStack(spacing: 12) {
                            ContentUnavailableView(
                                "尚無符合的學習集",
                                systemImage: "rectangle.stack.badge.plus",
                                description: Text("點擊右上角「+」建立你的第一個圖片單字卡學習集，或匯入免費多益／醫學詞庫。")
                            )
                            Button {
                                showCuratedCatalog = true
                            } label: {
                                Label("探索免費多益 / 醫學詞庫館", systemImage: "books.vertical.fill")
                            }
                            .buttonStyle(YanSecondaryButtonStyle())
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach(filteredSets) { set in
                            NavigationLink(value: set) {
                                studySetRow(set)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    YanHaptics.warning()
                                    setPendingDeletion = set
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    Text("我的學習集（\(filteredSets.count)）")
                }
                .listRowBackground(YanTheme.cardSurface)
            }
            .yanPageBackground()
            .navigationTitle("YanDeck")
            .navigationDestination(for: StudySet.self) { studySet in
                StudySetDetailView(studySet: studySet)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showFolderTagManager = true
                    } label: {
                        Label("資料夾", systemImage: "folder.badge.gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showCuratedCatalog = true
                        } label: {
                            Label("免費多益 / 醫學詞庫館", systemImage: "books.vertical.fill")
                        }
                        Button {
                            showNewSetSheet = true
                        } label: {
                            Label("建立新學習集", systemImage: "plus.rectangle.on.folder")
                        }
                        Button {
                            showBatchImport = true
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
            .sheet(isPresented: $showNewSetSheet) {
                StudySetEditorSheet { createdSet in
                    navigationPath.append(createdSet)
                }
            }
            .sheet(isPresented: $showBatchImport) {
                BatchImportSheet(targetStudySet: nil)
            }
            .sheet(isPresented: $showFolderTagManager) {
                FolderTagManageSheet()
            }
            .sheet(isPresented: $showCuratedCatalog) {
                CuratedCatalogSheet()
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

    private func studySetRow(_ set: StudySet) -> some View {
        let coverFile = set.sortedCards.compactMap { $0.frontImageFile ?? $0.backImageFile }.first
        let photoCardCount = set.cards.filter(\.hasAnyImage).count

        return HStack(alignment: .top, spacing: 12) {
            if let coverFile, let thumb = MediaStore.shared.loadThumbnail(fileName: coverFile) {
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
                        Image(systemName: set.folder?.iconName ?? "rectangle.stack.fill")
                            .foregroundStyle(YanTheme.brandRose)
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Text(set.title)
                        .font(.headline)
                        .foregroundStyle(YanTheme.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("\(set.cards.count) 卡")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(YanTheme.softSurface)
                        .foregroundStyle(YanTheme.brandRose)
                        .clipShape(Capsule())
                        .fixedSize()
                }

                if !set.summary.isEmpty {
                    Text(set.summary)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let folder = set.folder {
                        HStack(spacing: 4) {
                            Image(systemName: folder.iconName)
                                .font(.caption2)
                            Text(folder.name)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color(hex: folder.colorHex))
                    }

                    if photoCardCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "photo")
                                .font(.caption2)
                            Text("\(photoCardCount)")
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(YanTheme.mutedInk)
                        .fixedSize()
                    }

                    Spacer(minLength: 6)

                    if !set.cards.isEmpty {
                        Text("已練 \(set.practicedCount)/\(set.cards.count)")
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(set.practicedCount > 0 ? YanTheme.ink : YanTheme.mutedInk)
                            .fixedSize()
                    }
                }

                if !set.cards.isEmpty {
                    YanPracticeProgressBar(
                        mastered: set.masteredCount,
                        learning: set.learningCount,
                        total: set.cards.count,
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
    }
}
