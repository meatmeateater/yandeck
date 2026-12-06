import SwiftUI
import SwiftData

struct SmartCardGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet

    @State private var inputText = ""
    @State private var drafts: [GeneratedCardDraft] = []
    @State private var usedEngine: CardGeneratorEngineKind?
    @State private var isGenerating = false
    @State private var useOptionalBYOK = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        YanFormFieldLabel(title: "貼上課堂筆記或單字清單")
                        TextEditor(text: $inputText)
                            .frame(minHeight: 130)
                            .overlay(alignment: .topLeading) {
                                if inputText.isEmpty {
                                    Text("貼上課堂筆記、文章段落，或「單字 : 解釋」清單...")
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 8)
                                        .padding(.leading, 4)
                                        .allowsHitTesting(false)
                                }
                            }
                    }

                    if !(UserDefaults.standard.string(forKey: OptionalEndpointCardGenerator.endpointKey) ?? "").isEmpty {
                        Toggle("使用設定頁的自訂外部 API (BYOK)", isOn: $useOptionalBYOK)
                            .font(.subheadline)
                    }

                    Button {
                        generate()
                    } label: {
                        HStack(spacing: 8) {
                            if isGenerating {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(isGenerating ? "正在生成卡片..." : "免費智慧生成單字卡")
                        }
                    }
                    .buttonStyle(YanPrimaryButtonStyle())
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
                } header: {
                    Text("輸入來源文字")
                } footer: {
                    Text(
                        CardGeneratorFactory.isAppleFoundationModelAvailable
                        ? "此裝置支援 Apple 裝置端模型（完全免費離線）；亦內建 NaturalLanguage 筆記切卡引擎。"
                        : "將使用內建免費離線 NaturalLanguage 引擎自動辨識詞性、例句與結構化筆記。"
                    )
                }
                .listRowBackground(YanTheme.cardSurface)

                if !drafts.isEmpty {
                    Section {
                        ForEach($drafts) { $draft in
                            HStack(alignment: .top, spacing: 10) {
                                Button {
                                    draft.isSelected.toggle()
                                } label: {
                                    Image(systemName: draft.isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(draft.isSelected ? YanTheme.brandRose : YanTheme.mutedInk)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 6) {
                                    TextField("正面", text: $draft.term)
                                        .font(.headline)
                                    TextField("背面", text: $draft.definition, axis: .vertical)
                                        .font(.subheadline)
                                        .foregroundStyle(YanTheme.mutedInk)
                                    if !draft.notes.isEmpty {
                                        TextField("筆記/例句", text: $draft.notes)
                                            .font(.caption)
                                            .foregroundStyle(YanTheme.mutedInk)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        HStack {
                            Text("預覽與勾選（\(drafts.filter(\.isSelected).count) 張）")
                            Spacer()
                            if let usedEngine {
                                Text(usedEngine.title)
                                    .font(.caption2)
                                    .foregroundStyle(YanTheme.mutedInk)
                            }
                        }
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }
            }
            .yanPageBackground()
            .navigationTitle("智慧生卡與補例句")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加入學習集") {
                        commitSelectedDrafts()
                    }
                    .fontWeight(.semibold)
                    .disabled(drafts.filter(\.isSelected).isEmpty)
                }
            }
            .alert("生成失敗", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("確定", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func generate() {
        let source = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return }
        isGenerating = true
        Task {
            do {
                if useOptionalBYOK {
                    let result = try await OptionalEndpointCardGenerator().generateCards(from: source, maxCount: 12)
                    await MainActor.run {
                        drafts = result
                        usedEngine = .optionalBYOK
                        isGenerating = false
                    }
                } else {
                    let result = await CardGeneratorFactory.generateBestFree(from: source, maxCount: 12)
                    await MainActor.run {
                        drafts = result.cards
                        usedEngine = result.engine
                        isGenerating = false
                    }
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isGenerating = false
                }
            }
        }
    }

    private func commitSelectedDrafts() {
        YanHaptics.success()
        var nextOrder = (studySet.cards.map(\.sortOrder).max() ?? -1) + 1
        for draft in drafts where draft.isSelected {
            let card = Flashcard(
                term: draft.term.trimmingCharacters(in: .whitespacesAndNewlines),
                definition: draft.definition.trimmingCharacters(in: .whitespacesAndNewlines),
                notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                sortOrder: nextOrder,
                studySet: studySet
            )
            nextOrder += 1
            modelContext.insert(card)
            studySet.cards.append(card)
        }
        studySet.updatedAt = Date()
        try? modelContext.save()
        dismiss()
    }
}
