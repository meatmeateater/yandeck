import SwiftUI
import PhotosUI
import Translation

struct OCRScannerSheet: View {
    @Environment(\.dismiss) private var dismiss

    enum Mode {
        case fillSingleCard(onApply: (_ target: TargetField, _ text: String) -> Void)
        case batchCreate(onCreateCards: (_ drafts: [GeneratedCardDraft]) -> Void)
    }

    enum TargetField: String, CaseIterable, Identifiable {
        case term = "正面"
        case definition = "背面"
        case notes = "筆記"
        var id: String { rawValue }
    }

    enum OCRModeTab: String, CaseIterable, Identifiable {
        case tapWord = "點詞速建（教科書）"
        case rawLines = "整行選取"
        var id: String { rawValue }
    }

    let mode: Mode

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showCameraUnavailable = false
    @State private var scannedImage: UIImage?
    @State private var recognizedLines: [String] = []
    @State private var wordCandidates: [TextbookWordCandidate] = []
    @State private var selectedWord: TextbookWordCandidate?
    @State private var tapWordDefinition = ""
    @State private var attachScannedPhoto = true
    @State private var showTranslationSheet = false
    @State private var showDictionarySheet = false
    @State private var savedBadgeText: String?

    @State private var ocrModeTab: OCRModeTab = .tapWord
    @State private var selectedLineIndices: Set<Int> = []
    @State private var isScanning = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("選擇或拍攝課本／講義圖片") {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle")
                                Text("相簿選圖")
                            }
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(YanTheme.brandRose)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)

                        Button {
                            if CameraPickerView.isCameraAvailable {
                                showCamera = true
                            } else {
                                showCameraUnavailable = true
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "camera")
                                Text("拍照掃描")
                            }
                        }
                        .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                    }
                    .padding(.vertical, 4)

                    if let scannedImage {
                        Image(uiImage: scannedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 165)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .listRowBackground(YanTheme.cardSurface)

                if isScanning {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("正在使用 Vision 離線辨識課本文字...")
                                .font(.subheadline)
                                .foregroundStyle(YanTheme.mutedInk)
                        }
                    }
                    .listRowBackground(YanTheme.cardSurface)
                } else if !recognizedLines.isEmpty {
                    Section {
                        Picker("擷取模式", selection: $ocrModeTab) {
                            ForEach(OCRModeTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .listRowBackground(YanTheme.cardSurface)

                    if ocrModeTab == .tapWord {
                        tapWordSection
                    } else {
                        rawLinesSection
                    }
                }
            }
            .yanPageBackground()
            .navigationTitle("教科書掃描建卡 (OCR)")
            .navigationBarTitleDisplayMode(.inline)
            .translationPresentation(isPresented: $showTranslationSheet, text: selectedWord?.word ?? "") { translated in
                tapWordDefinition = translated
            }
            .sheet(isPresented: $showDictionarySheet) {
                SystemDictionarySheet(term: selectedWord?.word ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
            .onChange(of: selectedPhoto) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await runOCR(on: image)
                    }
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraPickerView(sourceType: .camera) { image in
                    Task { await runOCR(on: image) }
                }
            }
            .alert("無法開啟相機", isPresented: $showCameraUnavailable) {
                Button("好", role: .cancel) {}
            } message: {
                Text("目前裝置或模擬器沒有實體相機，請改用「相簿選圖」。")
            }
            .alert("辨識失敗", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("確定", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var tapWordSection: some View {
        Section {
            if wordCandidates.isEmpty {
                Text("未偵測到英文單字，可切換至「整行選取」。")
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(wordCandidates) { candidate in
                            let isSelected = selectedWord?.id == candidate.id
                            Button {
                                YanHaptics.selection()
                                selectedWord = candidate
                                tapWordDefinition = ""
                                savedBadgeText = nil
                            } label: {
                                HStack(spacing: 4) {
                                    if candidate.isMedicalLikely {
                                        Circle()
                                            .fill(isSelected ? .white : YanTheme.mauveAccent)
                                            .frame(width: 6, height: 6)
                                    }
                                    Text(candidate.word)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 11)
                                .frame(minHeight: 36)
                                .background(isSelected ? YanTheme.brandRose : YanTheme.softSurface)
                                .foregroundStyle(isSelected ? .white : YanTheme.ink)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } header: {
            Text("點選課本生詞（紫點代表具醫學字根）")
        }
        .listRowBackground(YanTheme.cardSurface)

        if let word = selectedWord {
            Section("極速建卡預覽：\(word.word)") {
                VStack(alignment: .leading, spacing: 8) {
                    if let morph = word.morphologyHint {
                        Text(morph)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(YanTheme.softSurface)
                            .foregroundStyle(YanTheme.mauveAccent)
                            .clipShape(Capsule())
                    } else if !word.posHint.isEmpty {
                        Text(word.posHint)
                            .font(.caption2)
                            .foregroundStyle(YanTheme.mutedInk)
                    }

                    Text("課本原句：\(word.sourceSentence)")
                        .font(.caption)
                        .foregroundStyle(YanTheme.mutedInk)

                    TextField("輸入或點擊下方「原生翻譯」填入中文解釋", text: $tapWordDefinition)
                        .textFieldStyle(.roundedBorder)

                    HStack(spacing: 10) {
                        Button {
                            showTranslationSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "translate")
                                Text("原生翻譯")
                            }
                        }
                        .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))

                        Button {
                            showDictionarySheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "character.book.closed")
                                Text("查內建字典")
                            }
                        }
                        .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                    }

                    if case .fillSingleCard(let onApply) = mode {
                        Button("帶入正面詞彙與課本例句") {
                            onApply(.term, word.word)
                            onApply(.notes, word.sourceSentence)
                            if !tapWordDefinition.isEmpty {
                                onApply(.definition, tapWordDefinition)
                            }
                            dismiss()
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    } else if case .batchCreate(let onCreateCards) = mode {
                        Button("加入「\(word.word)」到學習集") {
                            let def = tapWordDefinition.trimmingCharacters(in: .whitespacesAndNewlines)
                            let draft = GeneratedCardDraft(
                                term: word.word,
                                definition: def.isEmpty ? "（請補充解釋）" : def,
                                notes: word.sourceSentence
                            )
                            onCreateCards([draft])
                            YanHaptics.success()
                            savedBadgeText = "已加入「\(word.word)」✓"
                        }
                        .buttonStyle(YanPrimaryButtonStyle())
                    }

                    if let savedBadgeText {
                        Text(savedBadgeText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YanTheme.berrySuccess)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(YanTheme.cardSurface)
        }
    }

    @ViewBuilder
    private var rawLinesSection: some View {
        Section("辨識結果（點選欲使用的文字行）") {
            ForEach(Array(recognizedLines.enumerated()), id: \.offset) { index, line in
                HStack {
                    Image(systemName: selectedLineIndices.contains(index) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selectedLineIndices.contains(index) ? YanTheme.brandRose : YanTheme.mutedInk)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(YanTheme.ink)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if selectedLineIndices.contains(index) {
                        selectedLineIndices.remove(index)
                    } else {
                        selectedLineIndices.insert(index)
                    }
                }
            }
        }
        .listRowBackground(YanTheme.cardSurface)

        Section("套用動作") {
            switch mode {
            case .fillSingleCard(let onApply):
                let joined = selectedText
                ForEach(TargetField.allCases) { field in
                    Button("填入「\(field.rawValue)」欄位") {
                        onApply(field, joined)
                        dismiss()
                    }
                    .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                    .disabled(joined.isEmpty)
                }
            case .batchCreate(let onCreateCards):
                Button("智慧切分成多張單字卡") {
                    let sourceText = selectedText
                    Task {
                        let drafts = await CardGeneratorFactory.generateBestFree(from: sourceText).cards
                        await MainActor.run {
                            onCreateCards(drafts)
                            dismiss()
                        }
                    }
                }
                .buttonStyle(YanPrimaryButtonStyle())
                .disabled(selectedText.isEmpty)
            }
        }
        .listRowBackground(YanTheme.cardSurface)
    }

    private var selectedText: String {
        recognizedLines.enumerated()
            .filter { selectedLineIndices.contains($0.offset) }
            .map(\.element)
            .joined(separator: "\n")
    }

    private func runOCR(on image: UIImage) async {
        await MainActor.run {
            scannedImage = image
            isScanning = true
            recognizedLines = []
            wordCandidates = []
            selectedWord = nil
            selectedLineIndices = []
        }
        do {
            let lines = try await OCRService.recognizeLines(from: image)
            let words = ClozeSentenceEngine.extractWords(from: lines)
            await MainActor.run {
                recognizedLines = lines
                wordCandidates = words
                selectedWord = words.first
                selectedLineIndices = Set(lines.indices)
                isScanning = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isScanning = false
            }
        }
    }
}
