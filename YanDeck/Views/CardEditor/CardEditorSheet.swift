import SwiftUI
import SwiftData
import PhotosUI

struct CardEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let studySet: StudySet
    let existingCard: Flashcard?

    @State private var term: String
    @State private var definition: String
    @State private var notes: String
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
    @State private var errorMessage: String?

    @State private var audioService = AudioRecorderService.shared

    enum CardSide: Identifiable {
        case front, back
        var id: Self { self }
    }

    init(studySet: StudySet, existingCard: Flashcard? = nil) {
        self.studySet = studySet
        self.existingCard = existingCard
        _term = State(initialValue: existingCard?.term ?? "")
        _definition = State(initialValue: existingCard?.definition ?? "")
        _notes = State(initialValue: existingCard?.notes ?? "")
        _isStarred = State(initialValue: existingCard?.isStarred ?? false)
        _frontImageFile = State(initialValue: existingCard?.frontImageFile)
        _backImageFile = State(initialValue: existingCard?.backImageFile)
        _customAudioFile = State(initialValue: existingCard?.customAudioFile)
        _occlusions = State(initialValue: existingCard?.occlusions ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showOCRScanner = true
                    } label: {
                        Label("拍照 / 選圖掃描文字填入 (OCR)", systemImage: "text.viewfinder")
                    }
                } header: {
                    Text("快速擷取工具")
                }

                Section {
                    TextField("正面詞彙 / 問題（可留空僅放圖片）", text: $term, axis: .vertical)
                        .lineLimit(1...4)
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
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("正面 (Front)")
                }

                Section {
                    TextField("背面解釋 / 答案", text: $definition, axis: .vertical)
                        .lineLimit(1...5)
                    imagePickerRow(side: .back, fileName: backImageFile, photoSelection: $backPhotoItem)
                } header: {
                    Text("背面 (Back)")
                }

                Section("自訂語音筆記（.m4a 離線錄音）") {
                    HStack(spacing: 12) {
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
                            Label(
                                audioService.isRecording ? "停止錄音" : (customAudioFile == nil ? "開始錄音" : "重新錄音"),
                                systemImage: audioService.isRecording ? "stop.circle.fill" : "mic.circle.fill"
                            )
                            .foregroundStyle(audioService.isRecording ? .red : Color.accentColor)
                        }
                        .buttonStyle(.bordered)

                        if let audioFile = customAudioFile, !audioService.isRecording {
                            Button {
                                audioService.play(fileName: audioFile)
                            } label: {
                                Label(audioService.isPlaying ? "停止" : "試聽", systemImage: audioService.isPlaying ? "stop.fill" : "play.fill")
                            }
                            .buttonStyle(.bordered)

                            Button(role: .destructive) {
                                audioService.stopAll()
                                pendingDeletedFiles.append(audioFile)
                                customAudioFile = nil
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    if let recorderErr = audioService.errorMessage {
                        Text(recorderErr)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("例句與補充筆記") {
                    TextField("選填：例句、記憶口訣、詞性補充", text: $notes, axis: .vertical)
                        .lineLimit(2...6)

                    Button {
                        let suggestion = NLPCardGenerator().suggestExampleNote(term: term, definition: definition)
                        if !suggestion.isEmpty {
                            notes = notes.isEmpty ? suggestion : "\(notes)\n\(suggestion)"
                        }
                    } label: {
                        Label("自動分析詞性並產生記憶提示", systemImage: "wand.and.stars")
                    }
                    .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Toggle("標記為星號重點 ⭐", isOn: $isStarred)
                }
            }
            .navigationTitle(existingCard == nil ? "新增單字卡" : "編輯單字卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        audioService.stopAll()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { saveCard() }
                        .disabled(!canSave)
                }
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
            .sheet(isPresented: $showOCRScanner) {
                OCRScannerSheet(mode: .fillSingleCard { target, text in
                    switch target {
                    case .term: term = text
                    case .definition: definition = text
                    case .notes: notes = text
                    }
                })
            }
            .alert("無法開啟相機", isPresented: $showCameraUnavailableAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text("目前裝置或模擬器沒有實體相機，請改用「從相簿選圖」。")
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
                            .frame(height: 180)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        removeImage(for: side)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white, .black.opacity(0.65))
                    }
                    .padding(6)
                }
            }

            HStack(spacing: 12) {
                PhotosPicker(selection: photoSelection, matching: .images) {
                    Label("從相簿選圖", systemImage: "photo.on.rectangle")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)

                Button {
                    if CameraPickerView.isCameraAvailable {
                        activeCameraSide = side
                    } else {
                        showCameraUnavailableAlert = true
                    }
                } label: {
                    Label("拍照", systemImage: "camera")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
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
        let trimmedTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDefinition = definition.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existingCard {
            existingCard.term = trimmedTerm
            existingCard.definition = trimmedDefinition
            existingCard.notes = trimmedNotes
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
