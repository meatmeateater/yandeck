import SwiftUI
import SwiftData

struct LibraryHomeView: View {
    @Environment(\.modelContext) private var modelContext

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
    @State private var navigationPath: [StudySet] = []

    private var filteredSets: [StudySet] {
        studySets.filter { set in
            let matchFolder = selectedFolderID == nil || set.folder?.id == selectedFolderID
            let matchTag = selectedTagID == nil || set.tags.contains(where: { $0.id == selectedTagID })
            return matchFolder && matchTag
        }
    }

    private var dueCount: Int {
        let now = Date()
        return studySets.reduce(0) { $0 + $1.dueCards(asOf: now).count }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            List {
                if dueCount > 0 {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "clock.badge.checkmark.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("今日待複習卡片：\(dueCount) 張")
                                    .font(.headline)
                                Text("使用「今日複習」分頁依記憶曲線強化記憶")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if !folders.isEmpty || !tags.isEmpty {
                    Section("分類篩選") {
                        filterChipsBar
                    }
                }

                Section {
                    if filteredSets.isEmpty {
                        ContentUnavailableView(
                            "尚無符合的學習集",
                            systemImage: "rectangle.stack.badge.plus",
                            description: Text("點擊右上角「+」建立你的第一個圖片單字卡學習集。")
                        )
                    } else {
                        ForEach(filteredSets) { set in
                            NavigationLink(value: set) {
                                studySetRow(set)
                            }
                        }
                        .onDelete(perform: deleteStudySets)
                    }
                } header: {
                    Text("我的學習集（\(filteredSets.count)）")
                }
            }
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
                    color: Color.accentColor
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
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? color : color.opacity(0.12))
            .foregroundStyle(isSelected ? .white : color)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func studySetRow(_ set: StudySet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(set.title)
                    .font(.headline)
                Spacer()
                Text("\(set.cards.count) 卡")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.12))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())
            }

            if !set.summary.isEmpty {
                Text(set.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 10) {
                if let folder = set.folder {
                    Label(folder.name, systemImage: folder.iconName)
                        .font(.caption2)
                        .foregroundStyle(Color(hex: folder.colorHex))
                }

                ForEach(set.tags.prefix(3)) { tag in
                    Text("#\(tag.name)")
                        .font(.caption2)
                        .foregroundStyle(Color(hex: tag.colorHex))
                }

                Spacer()

                if !set.cards.isEmpty {
                    Text("熟記 \(set.masteredCount)/\(set.cards.count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func deleteStudySets(at offsets: IndexSet) {
        let targets = offsets.map { filteredSets[$0] }
        for set in targets {
            for file in set.allReferencedMediaFiles {
                MediaStore.shared.deleteMedia(fileName: file)
            }
            modelContext.delete(set)
        }
        try? modelContext.save()
    }
}
