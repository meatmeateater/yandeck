import SwiftUI
import SwiftData

struct FolderTagManageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Folder.createdAt) private var folders: [Folder]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var newFolderName = ""
    @State private var selectedFolderColor = YanPalette.swatches[0].hex
    @State private var selectedFolderIcon = YanPalette.folderIcons[0]

    @State private var newTagName = ""
    @State private var selectedTagColor = YanPalette.swatches[1].hex

    var body: some View {
        NavigationStack {
            List {
                Section("新增資料夾") {
                    TextField("資料夾名稱（例如：多益、解剖學）", text: $newFolderName)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(YanPalette.swatches, id: \.hex) { swatch in
                                Circle()
                                    .fill(Color(hex: swatch.hex))
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        if selectedFolderColor == swatch.hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .onTapGesture { selectedFolderColor = swatch.hex }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(YanPalette.folderIcons, id: \.self) { icon in
                                Image(systemName: icon)
                                    .font(.body)
                                    .frame(width: 34, height: 34)
                                    .background(selectedFolderIcon == icon ? Color(hex: selectedFolderColor).opacity(0.2) : Color.secondary.opacity(0.1))
                                    .foregroundStyle(selectedFolderIcon == icon ? Color(hex: selectedFolderColor) : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .onTapGesture { selectedFolderIcon = icon }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Button("建立資料夾") {
                        addFolder()
                    }
                    .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !folders.isEmpty {
                    Section("現有資料夾") {
                        ForEach(folders) { folder in
                            HStack {
                                Image(systemName: folder.iconName)
                                    .foregroundStyle(Color(hex: folder.colorHex))
                                Text(folder.name)
                                Spacer()
                                Text("\(folder.sets.count) 組")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete(perform: deleteFolders)
                    }
                }

                Section("新增標籤") {
                    TextField("標籤名稱（例如：常錯、必考）", text: $newTagName)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(YanPalette.swatches, id: \.hex) { swatch in
                                Circle()
                                    .fill(Color(hex: swatch.hex))
                                    .frame(width: 24, height: 24)
                                    .overlay {
                                        if selectedTagColor == swatch.hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption2.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .onTapGesture { selectedTagColor = swatch.hex }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Button("建立標籤") {
                        addTag()
                    }
                    .disabled(newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !tags.isEmpty {
                    Section("現有標籤") {
                        ForEach(tags) { tag in
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 12, height: 12)
                                Text(tag.name)
                                Spacer()
                                Text("\(tag.sets.count) 組")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete(perform: deleteTags)
                    }
                }
            }
            .navigationTitle("管理資料夾與標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func addFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        modelContext.insert(Folder(name: name, colorHex: selectedFolderColor, iconName: selectedFolderIcon))
        try? modelContext.save()
        newFolderName = ""
    }

    private func deleteFolders(offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(folders[index])
        }
        try? modelContext.save()
    }

    private func addTag() {
        let name = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        modelContext.insert(Tag(name: name, colorHex: selectedTagColor))
        try? modelContext.save()
        newTagName = ""
    }

    private func deleteTags(offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(tags[index])
        }
        try? modelContext.save()
    }
}
