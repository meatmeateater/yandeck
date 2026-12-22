import SwiftUI
import SwiftData

struct CuratedCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \StudySet.title) private var existingSets: [StudySet]
    @State private var importedTitle: String?

    var body: some View {
        NavigationStack {
            List {
                if let importedTitle {
                    Section {
                        Label("已成功匯入「\(importedTitle)」！可至學習集列表開始練習。", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(YanTheme.berrySuccess)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }

                Section {
                    ForEach(CuratedDeckCatalog.allPacks) { pack in
                        let alreadyImported = existingSets.contains(where: { $0.title == pack.title })
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(pack.category)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: pack.accentHex).opacity(0.16))
                                    .foregroundStyle(Color(hex: pack.accentHex))
                                    .clipShape(Capsule())
                                Spacer()
                                Text("\(pack.cardCount) 張卡片")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(YanTheme.mutedInk)
                            }

                            Text(pack.title)
                                .font(.headline)
                                .foregroundStyle(YanTheme.ink)

                            Text(pack.subtitle)
                                .font(.caption)
                                .foregroundStyle(YanTheme.mutedInk)

                            HStack(spacing: 6) {
                                ForEach(pack.tags, id: \.self) { tag in
                                    Text("#\(tag)")
                                        .font(.caption2)
                                        .foregroundStyle(Color(hex: pack.accentHex))
                                }
                            }

                            if alreadyImported {
                                Button("已內建／已匯入（再建一份副本）") {
                                    if let created = try? CuratedDeckCatalog.importPack(id: pack.id, into: modelContext) {
                                        YanHaptics.success()
                                        importedTitle = created.title
                                        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
                                    }
                                }
                                .buttonStyle(YanSecondaryButtonStyle())
                            } else {
                                Button("一鍵免費匯入") {
                                    if let created = try? CuratedDeckCatalog.importPack(id: pack.id, into: modelContext) {
                                        YanHaptics.success()
                                        importedTitle = created.title
                                        WidgetSnapshotStore.refreshSnapshot(context: modelContext)
                                    }
                                }
                                .buttonStyle(YanPrimaryButtonStyle())
                            }
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(YanTheme.cardSurface)
                    }
                } header: {
                    Text("免費開箱詞庫（完全離線 · 匯入後可自由增修照片）")
                }
            }
            .yanPageBackground()
            .navigationTitle("精選免費詞庫館")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
