import SwiftUI
import PhotosUI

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

    let mode: Mode

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showCameraUnavailable = false
    @State private var scannedImage: UIImage?
    @State private var recognizedLines: [String] = []
    @State private var selectedLineIndices: Set<Int> = []
    @State private var isScanning = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("選擇或拍攝圖片") {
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
                            .frame(maxHeight: 170)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .listRowBackground(YanTheme.cardSurface)

                if isScanning {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("正在使用 Vision 離線辨識文字...")
                                .font(.subheadline)
                                .foregroundStyle(YanTheme.mutedInk)
                        }
                    }
                    .listRowBackground(YanTheme.cardSurface)
                } else if !recognizedLines.isEmpty {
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
            }
            .yanPageBackground()
            .navigationTitle("拍照掃描文字 (OCR)")
            .navigationBarTitleDisplayMode(.inline)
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
            selectedLineIndices = []
        }
        do {
            let lines = try await OCRService.recognizeLines(from: image)
            await MainActor.run {
                recognizedLines = lines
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
