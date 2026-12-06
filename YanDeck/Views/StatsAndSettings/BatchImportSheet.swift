import SwiftUI
import SwiftData

struct BatchImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let targetStudySet: StudySet?

    @State private var newSetTitle = ""
    @State private var rawText = ""
    @State private var fieldDelimiterOption: FieldDelimiterOption = .tab
    @State private var customFieldDelimiter = ":"

    enum FieldDelimiterOption: String, CaseIterable, Identifiable {
        case tab = "Tab (Quizlet 預設)"
        case comma = "逗號 (,)"
        case semicolon = "分號 (;)"
        case colon = "冒號 (:)"
        case custom = "自訂"
        var id: String { rawValue }

        var delimiter: String {
            switch self {
            case .tab: return "\t"
            case .comma: return ","
            case .semicolon: return ";"
            case .colon: return ":"
            case .custom: return ""
            }
        }
    }

    private var activeDelimiter: String {
        fieldDelimiterOption == .custom ? customFieldDelimiter : fieldDelimiterOption.delimiter
    }

    private var parsedDrafts: [GeneratedCardDraft] {
        DeckPackageCodec.parseDelimitedText(rawText, fieldDelimiter: activeDelimiter)
    }

    var body: some View {
        NavigationStack {
            Form {
                if targetStudySet == nil {
                    Section("學習集目標") {
                        VStack(alignment: .leading, spacing: 6) {
                            YanFormFieldLabel(title: "新學習集名稱")
                            TextField("例如：多益必背片語", text: $newSetTitle)
                                .textFieldStyle(.roundedBorder)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("分隔符號") {
                    Picker("欄位分隔", selection: $fieldDelimiterOption) {
                        ForEach(FieldDelimiterOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }
                    if fieldDelimiterOption == .custom {
                        TextField("輸入自訂分隔符（例如：| 或 ->）", text: $customFieldDelimiter)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        YanFormFieldLabel(
                            title: "貼上批次文字（支援 CSV / TSV）",
                            subtitle: "每行格式：正面詞彙 [分隔符] 背面解釋 [分隔符] 選填筆記"
                        )
                        TextEditor(text: $rawText)
                            .frame(minHeight: 150)
                            .font(.callout.monospaced())
                            .overlay(alignment: .topLeading) {
                                if rawText.isEmpty {
                                    Text("apple\t蘋果\tAn apple a day\nbanana\t香蕉")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 8)
                                        .padding(.leading, 4)
                                        .allowsHitTesting(false)
                                }
                            }
                    }
                    .padding(.vertical, 4)
                }

                Section("即時預覽（\(parsedDrafts.count) 張）") {
                    if parsedDrafts.isEmpty {
                        Text("尚未解析到有效卡片，請檢查分隔符號與換行格式。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(parsedDrafts.prefix(10)) { draft in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(draft.term)
                                    .font(.subheadline.weight(.semibold))
                                Text(draft.definition)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !draft.notes.isEmpty {
                                    Text(draft.notes)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        if parsedDrafts.count > 10 {
                            Text("⋯ 還有 \(parsedDrafts.count - 10) 張卡片")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .yanPageBackground()
            .navigationTitle("批次匯入文字 / CSV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("匯入 \(parsedDrafts.count) 張") {
                        commitImport()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canImport)
                }
            }
        }
    }

    private var canImport: Bool {
        guard !parsedDrafts.isEmpty else { return false }
        if targetStudySet == nil {
            return !newSetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    private func commitImport() {
        YanHaptics.success()
        let destinationSet: StudySet
        if let targetStudySet {
            destinationSet = targetStudySet
        } else {
            let newSet = StudySet(title: newSetTitle.trimmingCharacters(in: .whitespacesAndNewlines))
            modelContext.insert(newSet)
            destinationSet = newSet
        }

        var nextOrder = (destinationSet.cards.map(\.sortOrder).max() ?? -1) + 1
        for draft in parsedDrafts {
            let card = Flashcard(
                term: draft.term,
                definition: draft.definition,
                notes: draft.notes,
                sortOrder: nextOrder,
                studySet: destinationSet
            )
            nextOrder += 1
            modelContext.insert(card)
            destinationSet.cards.append(card)
        }
        destinationSet.updatedAt = Date()
        try? modelContext.save()
        dismiss()
    }
}
