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
        studySets.filter { set in
            let matchFolder = selectedFolderID == nil || set.folder?.id == selectedFolderID
            let matchTag = selectedTagID == nil || set.tags.contains(where: { $0.id == selectedTagID })
            return matchFolder && matchTag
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
                    }
                    .listRowBackground(YanTheme.cardSurface)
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
        let progress = set.cards.isEmpty ? 0.0 : Double(set.masteredCount) / Double(set.cards.count)

        return HStack(spacing: 12) {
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

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(set.title)
                        .font(.headline)
                        .foregroundStyle(YanTheme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text("\(set.cards.count) 卡")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(YanTheme.softSurface)
                        .foregroundStyle(YanTheme.brandRose)
                        .clipShape(Capsule())
                }

                if !set.summary.isEmpty {
                    Text(set.summary)
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let folder = set.folder {
                        Label(folder.name, systemImage: folder.iconName)
                            .font(.caption2)
                            .foregroundStyle(Color(hex: folder.colorHex))
                            .lineLimit(1)
                    }

                    if photoCardCount > 0 {
                        Label("\(photoCardCount)", systemImage: "photo")
                            .font(.caption2)
                            .foregroundStyle(YanTheme.mutedInk)
                            .fixedSize()
                    }

                    if let firstTag = set.tags.first {
                        Text("#\(firstTag.name)")
                            .font(.caption2)
                            .foregroundStyle(Color(hex: firstTag.colorHex))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if !set.cards.isEmpty {
                        Text("熟記 \(set.masteredCount)/\(set.cards.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YanTheme.mutedInk)
                            .fixedSize()
                    }
                }

                if !set.cards.isEmpty {
                    ProgressView(value: progress)
                        .tint(YanTheme.berrySuccess)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func deleteStudySet(_ set: StudySet) {
        for file in set.allReferencedMediaFiles {
            MediaStore.shared.deleteMedia(fileName: file)
        }
        modelContext.delete(set)
        try? modelContext.save()
    }
}
