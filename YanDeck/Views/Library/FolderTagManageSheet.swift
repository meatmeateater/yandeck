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
                    VStack(alignment: .leading, spacing: 6) {
                        YanFormFieldLabel(title: "資料夾名稱")
                        TextField("例如：多益、解剖學", text: $newFolderName)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(YanPalette.swatches, id: \.hex) { swatch in
                                YanHitIconButton {
                                    YanHaptics.selection()
                                    selectedFolderColor = swatch.hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: swatch.hex))
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            if selectedFolderColor == swatch.hex {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                }
                            }
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(YanPalette.folderIcons, id: \.self) { icon in
                                YanHitIconButton {
                                    YanHaptics.selection()
                                    selectedFolderIcon = icon
                                } label: {
                                    Image(systemName: icon)
                                        .font(.body)
                                        .frame(width: 36, height: 36)
                                        .background(selectedFolderIcon == icon ? Color(hex: selectedFolderColor).opacity(0.2) : Color.secondary.opacity(0.1))
                                        .foregroundStyle(selectedFolderIcon == icon ? Color(hex: selectedFolderColor) : .primary)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }

                    Button("建立資料夾") {
                        addFolder()
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .listRowBackground(YanTheme.cardSurface)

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
                                    .foregroundStyle(YanTheme.mutedInk)
                            }
                        }
                        .onDelete(perform: deleteFolders)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }

                Section("新增標籤") {
                    VStack(alignment: .leading, spacing: 6) {
                        YanFormFieldLabel(title: "標籤名稱")
                        TextField("例如：常錯、必考", text: $newTagName)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(YanPalette.swatches, id: \.hex) { swatch in
                                YanHitIconButton {
                                    YanHaptics.selection()
                                    selectedTagColor = swatch.hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: swatch.hex))
                                        .frame(width: 26, height: 26)
                                        .overlay {
                                            if selectedTagColor == swatch.hex {
                                                Image(systemName: "checkmark")
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                }
                            }
                        }
                    }

                    Button("建立標籤") {
                        addTag()
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .listRowBackground(YanTheme.cardSurface)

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
                                    .foregroundStyle(YanTheme.mutedInk)
                            }
                        }
                        .onDelete(perform: deleteTags)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }
            }
            .yanPageBackground()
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
        YanHaptics.success()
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
        YanHaptics.success()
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
