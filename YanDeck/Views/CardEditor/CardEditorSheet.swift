import SwiftUI
import SwiftData
import PhotosUI
import Translation
import UIKit

struct CardEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let existingCard: Flashcard?

    @State private var term: String
    @State private var definition: String
    @State private var notes: String
    @State private var phoneticOrMorphology: String
    @State private var isStarred: Bool

    @State private var frontImageFile: String?
    @State private var backImageFile: String?
    @State private var customAudioFile: String?
    @State private var occlusions: [OcclusionRect]
    @State private var pendingDeletedFiles: [String] = []

    @State private var frontPhotoItem: PhotosPickerItem?
    @State private var backPhotoItem: PhotosPickerItem?
    @State private var activeCameraSide: CardSide?
    @State private var showCameraUnavailableAlert = false
    @State private var showOcclusionEditor = false
    @State private var showOCRScanner = false
    @State private var showTranslationSheet = false
    @State private var showDictionarySheet = false
    @State private var clipboardCandidate: String?
    @State private var showOptionalExtras: Bool
    @State private var showDiscardConfirmation = false
    @State private var errorMessage: String?

    @State private var audioService = AudioRecorderService.shared

    private let initialTerm: String
    private let initialDefinition: String
    private let initialNotes: String
    private let initialMorphology: String
    private let initialStarred: Bool
    private let initialFrontImage: String?
    private let initialBackImage: String?
    private let initialAudio: String?
    private let initialOcclusions: [OcclusionRect]

    enum CardSide: Identifiable {
        case front, back
        var id: Self { self }
    }

    init(studySet: StudySet, existingCard: Flashcard? = nil) {
        self.studySet = studySet
        self.existingCard = existingCard
        let t = existingCard?.term ?? ""
        let d = existingCard?.definition ?? ""
        let n = existingCard?.notes ?? ""
        let m = existingCard?.phoneticOrMorphology ?? ""
        let s = existingCard?.isStarred ?? false
        let fImg = existingCard?.frontImageFile
        let bImg = existingCard?.backImageFile
        let aud = existingCard?.customAudioFile
        let occ = existingCard?.occlusions ?? []

        self.initialTerm = t
        self.initialDefinition = d
        self.initialNotes = n
        self.initialMorphology = m
        self.initialStarred = s
        self.initialFrontImage = fImg
        self.initialBackImage = bImg
        self.initialAudio = aud
        self.initialOcclusions = occ

        _term = State(initialValue: t)
        _definition = State(initialValue: d)
        _notes = State(initialValue: n)
        _phoneticOrMorphology = State(initialValue: m)
        _isStarred = State(initialValue: s)
        _frontImageFile = State(initialValue: fImg)
        _backImageFile = State(initialValue: bImg)
        _customAudioFile = State(initialValue: aud)
        _occlusions = State(initialValue: occ)
        _showOptionalExtras = State(initialValue: !n.isEmpty || aud != nil)
    }

    private var hasUnsavedChanges: Bool {
        term != initialTerm ||
        definition != initialDefinition ||
        notes != initialNotes ||
        phoneticOrMorphology != initialMorphology ||
        isStarred != initialStarred ||
        frontImageFile != initialFrontImage ||
        backImageFile != initialBackImage ||
        customAudioFile != initialAudio ||
        occlusions != initialOcclusions
    }

    var body: some View {
        NavigationStack {
            Form {
                if let clipboardCandidate, existingCard == nil, term.isEmpty {
                    Section {
                        Button {
                            YanHaptics.selection()
                            term = clipboardCandidate
                            if let analyzed = MedicalMorphologyAnalyzer.analyze(clipboardCandidate) {
                                phoneticOrMorphology = analyzed.formattedSummary
                            }
                            self.clipboardCandidate = nil
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "doc.on.clipboard")
                                    .foregroundStyle(YanTheme.brandRose)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("帶入剛複製的內容")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(YanTheme.ink)
                                    Text("「\(clipboardCandidate)」")
                                        .font(.caption)
                                        .foregroundStyle(YanTheme.mutedInk)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text("帶入")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(YanTheme.brandRose)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }

                Section {
                    livePreviewCard
                } header: {
                    Text("正面卡片即時預覽（照片與單字可同時顯示）")
                }
                .listRowBackground(YanTheme.cardSurface)

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        YanFormFieldLabel(
                            title: "正面文字（英文單字 / 醫學詞彙）",
                            subtitle: "可留空僅顯示照片，或與下方正面照片同時顯示"
                        )
                        TextField("例如：Pericarditis 或 comply", text: $term, axis: .vertical)
                            .lineLimit(1...4)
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
                            .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                showDictionarySheet = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "character.book.closed")
                                    Text("查內建字典")
                                }
                            }
                            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                            .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            YanFormFieldLabel(title: "字根拆解 / 詞性提示", isOptional: true)
                            Spacer()
                            Button("自動拆解字根") {
                                if let analyzed = MedicalMorphologyAnalyzer.analyze(term) {
                                    phoneticOrMorphology = analyzed.formattedSummary
                                    YanHaptics.success()
                                } else {
                                    let suggestion = NLPCardGenerator().suggestExampleNote(term: term, definition: definition)
                                    if !suggestion.isEmpty {
                                        phoneticOrMorphology = suggestion
                                    }
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YanTheme.mauveAccent)
                            .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        TextField("例如：peri-（周圍）+ card（心臟）+ -itis（發炎）", text: $phoneticOrMorphology)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)

                    imagePickerRow(side: .front, fileName: frontImageFile, photoSelection: $frontPhotoItem)

                    if let frontImageFile, MediaStore.shared.loadImage(fileName: frontImageFile) != nil {
                        Button {
                            showOcclusionEditor = true
                        } label: {
                            HStack {
                                Label("圖片遮罩挖空", systemImage: "rectangle.dashed.and.paperclip")
                                Spacer()
                                Text(occlusions.isEmpty ? "尚未設定" : "\(occlusions.count) 個遮罩")
                                    .font(.caption)
                                    .foregroundStyle(YanTheme.mutedInk)
                            }
                            .frame(minHeight: 36)
                        }
                    }
                } header: {
                    Text("正面 (Front)")
                }
                .listRowBackground(YanTheme.cardSurface)

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        YanFormFieldLabel(
                            title: "背面文字（中文解釋 / 定義）",
                            subtitle: "可與背面照片同時顯示在卡片背面"
                        )
                        TextField("例如：心包膜炎 / 遵守、服從", text: $definition, axis: .vertical)
                            .lineLimit(1...5)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(.vertical, 4)

                    imagePickerRow(side: .back, fileName: backImageFile, photoSelection: $backPhotoItem)
                } header: {
                    Text("背面 (Back)")
                }
                .listRowBackground(YanTheme.cardSurface)

                Section {
                    Button {
                        showOCRScanner = true
                    } label: {
                        Label("拍教科書點詞 / 掃描文字填入 (OCR)", systemImage: "text.viewfinder")
                            .frame(minHeight: 36)
                    }

                    Toggle("標記為星號重點 ⭐", isOn: $isStarred)
                } header: {
                    Text("快速輸入與重點標記")
                }
                .listRowBackground(YanTheme.cardSurface)

                Section {
                    DisclosureGroup("例句筆記（自動挖空用）與自訂錄音（選填）", isExpanded: $showOptionalExtras) {
                        VStack(alignment: .leading, spacing: 10) {
                            YanFormFieldLabel(
                                title: "英文例句或筆記",
                                isOptional: true,
                                subtitle: "填入含此單字的英文例句後，「今日智慧練習」會自動出挖空題"
                            )
                            TextField("例如：All contractors must comply with safety rules.", text: $notes, axis: .vertical)
                                .lineLimit(2...5)
                                .textFieldStyle(.roundedBorder)

                            Button {
                                let suggestion = NLPCardGenerator().suggestExampleNote(term: term, definition: definition)
                                if !suggestion.isEmpty {
                                    notes = notes.isEmpty ? suggestion : "\(notes)\n\(suggestion)"
                                }
                            } label: {
                                Label("自動產生詞性與記憶提示", systemImage: "wand.and.stars")
                            }
                            .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
                            .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Divider()

                            YanFormFieldLabel(title: "自訂語音筆記（.m4a 離線錄音）", isOptional: true)
                            HStack(spacing: 10) {
                                Button {
                                    audioService.toggleRecording { newFile in
                                        if let newFile {
                                            if let old = customAudioFile, old != newFile {
                                                pendingDeletedFiles.append(old)
                                            }
                                            customAudioFile = newFile
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: audioService.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                                        Text(audioService.isRecording ? "停止錄音" : (customAudioFile == nil ? "開始錄音" : "重新錄音"))
                                    }
                                    .foregroundStyle(audioService.isRecording ? YanTheme.coralAlert : YanTheme.brandRose)
                                }
                                .buttonStyle(YanSecondaryButtonStyle())

                                if let audioFile = customAudioFile, !audioService.isRecording {
                                    Button {
                                        audioService.play(fileName: audioFile)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: audioService.isPlaying ? "stop.fill" : "play.fill")
                                            Text(audioService.isPlaying ? "停止" : "試聽")
                                        }
                                    }
                                    .buttonStyle(YanSecondaryButtonStyle())

                                    YanHitIconButton {
                                        audioService.stopAll()
                                        pendingDeletedFiles.append(audioFile)
                                        customAudioFile = nil
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(YanTheme.coralAlert)
                                    }
                                    .accessibilityLabel("刪除錄音")
                                }
                            }

                            if let recorderErr = audioService.errorMessage {
                                Text(recorderErr)
                                    .font(.caption)
                                    .foregroundStyle(YanTheme.coralAlert)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listRowBackground(YanTheme.cardSurface)

                if !canSave {
                    Section {
                        Label("請在正面與背面各填入文字或選擇照片後即可儲存。", systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(YanTheme.mutedInk)
                    }
                    .listRowBackground(YanTheme.cardSurface)
                }
            }
            .yanPageBackground()
            .navigationTitle(existingCard == nil ? "新增單字卡" : "編輯單字卡")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(hasUnsavedChanges)
            .translationPresentation(isPresented: $showTranslationSheet, text: term) { translatedText in
                definition = translatedText
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            audioService.stopAll()
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { saveCard() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("要放棄尚未儲存的編輯嗎？", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
                Button("放棄變更", role: .destructive) {
                    audioService.stopAll()
                    dismiss()
                }
                Button("繼續編輯", role: .cancel) {}
            }
            .onAppear {
                detectClipboardCandidate()
            }
            .onDisappear {
                audioService.stopAll()
            }
            .onChange(of: frontPhotoItem) { _, newItem in
                loadPickedPhoto(newItem, for: .front)
            }
            .onChange(of: backPhotoItem) { _, newItem in
                loadPickedPhoto(newItem, for: .back)
            }
            .sheet(item: $activeCameraSide) { side in
                CameraPickerView(sourceType: .camera) { image in
                    savePickedUIImage(image, for: side)
                }
            }
            .sheet(isPresented: $showOcclusionEditor) {
                if let frontImageFile, let img = MediaStore.shared.loadImage(fileName: frontImageFile) {
                    ImageOcclusionEditorView(image: img, occlusions: $occlusions)
                }
            }
            .sheet(isPresented: $showDictionarySheet) {
                SystemDictionarySheet(term: term)
            }
            .sheet(isPresented: $showOCRScanner) {
                OCRScannerSheet(mode: .fillSingleCard { target, text in
                    switch target {
                    case .term:
                        term = text
                        if let analyzed = MedicalMorphologyAnalyzer.analyze(text) {
                            phoneticOrMorphology = analyzed.formattedSummary
                        }
                    case .definition: definition = text
                    case .notes: notes = text
                    }
                })
            }
            .alert("無法開啟相機", isPresented: $showCameraUnavailableAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text("目前裝置或模擬器沒有實體相機，請改用「相簿選圖」。")
            }
            .alert("發生錯誤", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("確定", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var livePreviewCard: some View {
        let trimmedTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(spacing: 8) {
            if let frontImageFile, let img = MediaStore.shared.loadImage(fileName: frontImageFile) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            Text(trimmedTerm.isEmpty ? (frontImageFile == nil ? "正面文字 / 照片預覽區" : "（純圖片正面）") : trimmedTerm)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(trimmedTerm.isEmpty && frontImageFile == nil ? YanTheme.mutedInk : YanTheme.ink)
                .multilineTextAlignment(.center)

            if !phoneticOrMorphology.isEmpty {
                Text(phoneticOrMorphology)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(YanTheme.mauveAccent)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private var canSave: Bool {
        let hasFront = !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || frontImageFile != nil
        let hasBack = !definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || backImageFile != nil
        return hasFront && hasBack
    }

    @ViewBuilder
    private func imagePickerRow(
        side: CardSide,
        fileName: String?,
        photoSelection: Binding<PhotosPickerItem?>
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let fileName, let image = MediaStore.shared.loadImage(fileName: fileName) {
                ZStack(alignment: .topTrailing) {
                    if side == .front && !occlusions.isEmpty {
                        OccludedImageView(image: image, occlusions: occlusions, revealAll: false)
                            .frame(height: 170)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 170)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    YanHitIconButton {
                        removeImage(for: side)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white, .black.opacity(0.68))
                    }
                    .accessibilityLabel("移除照片")
                }
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: photoSelection, matching: .images) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                        Text(fileName == nil ? "相簿選圖" : "更換照片")
                    }
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(YanTheme.brandRose)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(YanTheme.softSurface)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(YanTheme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                Button {
                    if CameraPickerView.isCameraAvailable {
                        activeCameraSide = side
                    } else {
                        showCameraUnavailableAlert = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera")
                        Text("相機拍照")
                    }
                }
                .buttonStyle(YanSecondaryButtonStyle(fillsWidth: true))
            }
        }
        .padding(.vertical, 4)
    }

    private func detectClipboardCandidate() {
        guard existingCard == nil, UIPasteboard.general.hasStrings,
              let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              (2...80).contains(raw.count) else { return }
        clipboardCandidate = raw
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?, for side: CardSide) {
        guard let item else { return }
        Task {
            do {
                if let data = try await item.loadTransferable(type: Data.self) {
                    let savedName = try MediaStore.shared.saveImageData(data)
                    await MainActor.run {
                        assignSavedFile(savedName, for: side)
                    }
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func savePickedUIImage(_ image: UIImage, for side: CardSide) {
        do {
            let savedName = try MediaStore.shared.saveImage(image)
            assignSavedFile(savedName, for: side)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func assignSavedFile(_ fileName: String, for side: CardSide) {
        switch side {
        case .front:
            if let old = frontImageFile { pendingDeletedFiles.append(old) }
            frontImageFile = fileName
            occlusions = []
        case .back:
            if let old = backImageFile { pendingDeletedFiles.append(old) }
            backImageFile = fileName
        }
    }

    private func removeImage(for side: CardSide) {
        switch side {
        case .front:
            if let old = frontImageFile { pendingDeletedFiles.append(old) }
            frontImageFile = nil
            occlusions = []
        case .back:
            if let old = backImageFile { pendingDeletedFiles.append(old) }
            backImageFile = nil
        }
    }

    private func saveCard() {
        audioService.stopAll()
        YanHaptics.success()
        let trimmedTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDefinition = definition.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMorph = phoneticOrMorphology.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existingCard {
            existingCard.term = trimmedTerm
            existingCard.definition = trimmedDefinition
            existingCard.notes = trimmedNotes
            existingCard.phoneticOrMorphology = trimmedMorph
            existingCard.isStarred = isStarred
            existingCard.frontImageFile = frontImageFile
            existingCard.backImageFile = backImageFile
            existingCard.customAudioFile = customAudioFile
            existingCard.occlusions = occlusions
        } else {
            let nextOrder = (studySet.cards.map(\.sortOrder).max() ?? -1) + 1
            let newCard = Flashcard(
                term: trimmedTerm,
                definition: trimmedDefinition,
                notes: trimmedNotes,
                sortOrder: nextOrder,
                isStarred: isStarred,
                frontImageFile: frontImageFile,
                backImageFile: backImageFile,
                customAudioFile: customAudioFile,
                occlusions: occlusions,
                phoneticOrMorphology: trimmedMorph,
                studySet: studySet
            )
            modelContext.insert(newCard)
            studySet.cards.append(newCard)
        }

        studySet.updatedAt = Date()
        try? modelContext.save()

        for oldFile in pendingDeletedFiles {
            MediaStore.shared.deleteMedia(fileName: oldFile)
        }
        dismiss()
    }
}
