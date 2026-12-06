import SwiftUI
import SwiftData

struct StudySetEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Folder.createdAt) private var folders: [Folder]
    @Query(sort: \Tag.name) private var tags: [Tag]

    let existingSet: StudySet?
    var onCreated: ((StudySet) -> Void)?

    @State private var title: String
    @State private var summary: String
    @State private var frontLang: String
    @State private var backLang: String
    @State private var selectedFolderID: UUID?
    @State private var selectedTagIDs: Set<UUID>

    init(existingSet: StudySet? = nil, onCreated: ((StudySet) -> Void)? = nil) {
        self.existingSet = existingSet
        self.onCreated = onCreated
        _title = State(initialValue: existingSet?.title ?? "")
        _summary = State(initialValue: existingSet?.summary ?? "")
        _frontLang = State(initialValue: existingSet?.frontLang ?? "en-US")
        _backLang = State(initialValue: existingSet?.backLang ?? "zh-TW")
        _selectedFolderID = State(initialValue: existingSet?.folder?.id)
        _selectedTagIDs = State(initialValue: Set(existingSet?.tags.map(\.id) ?? []))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本資訊") {
                    VStack(alignment: .leading, spacing: 6) {
                        YanFormFieldLabel(title: "學習集名稱")
                        TextField("例如：多益高頻 500 詞", text: $title)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        YanFormFieldLabel(title: "學習集簡介", isOptional: true)
                        TextField("例如：每天複習 20 張圖文卡", text: $summary, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(YanTheme.cardSurface)

                Section("語音朗讀預設語言") {
                    Picker("正面語言", selection: $frontLang) {
                        ForEach(SupportedLanguage.all) { lang in
                            Text(lang.label).tag(lang.code)
                        }
                    }
                    Picker("背面語言", selection: $backLang) {
                        ForEach(SupportedLanguage.all) { lang in
                            Text(lang.label).tag(lang.code)
                        }
                    }
                }
                .listRowBackground(YanTheme.cardSurface)

                Section("分類資料夾（選填）") {
                    Picker("資料夾", selection: $selectedFolderID) {
                        Text("未分類").tag(UUID?.none)
                        ForEach(folders) { folder in
                            Label(folder.name, systemImage: folder.iconName)
                                .tag(UUID?.some(folder.id))
                        }
                    }
                }
                .listRowBackground(YanTheme.cardSurface)

                if !tags.isEmpty {
                    Section("標籤（選填）") {
                        ForEach(tags) { tag in
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 10, height: 10)
                                Text(tag.name)
                                Spacer()
                                if selectedTagIDs.contains(tag.id) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(YanTheme.brandRose)
                                }
                            }
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                YanHaptics.selection()
                                if selectedTagIDs.contains(tag.id) {
                                    selectedTagIDs.remove(tag.id)
                                } else {
                                    selectedTagIDs.insert(tag.id)
                                }
                            }
                        }
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }
            }
            .yanPageBackground()
            .navigationTitle(existingSet == nil ? "建立學習集" : "編輯學習集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { saveStudySet() }
                        .fontWeight(.semibold)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveStudySet() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchedFolder = folders.first(where: { $0.id == selectedFolderID })
        let matchedTags = tags.filter { selectedTagIDs.contains($0.id) }

        YanHaptics.success()
        if let existingSet {
            existingSet.title = trimmedTitle
            existingSet.summary = trimmedSummary
            existingSet.frontLang = frontLang
            existingSet.backLang = backLang
            existingSet.folder = matchedFolder
            existingSet.tags = matchedTags
            existingSet.updatedAt = Date()
            try? modelContext.save()
        } else {
            let newSet = StudySet(
                title: trimmedTitle,
                summary: trimmedSummary,
                frontLang: frontLang,
                backLang: backLang,
                folder: matchedFolder,
                tags: matchedTags
            )
            modelContext.insert(newSet)
            try? modelContext.save()
            onCreated?(newSet)
        }
        dismiss()
    }
}
