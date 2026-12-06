import SwiftUI

struct ImageOcclusionEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let image: UIImage
    @Binding var occlusions: [OcclusionRect]

    @State private var draftStart: CGPoint?
    @State private var draftCurrent: CGPoint?
    @State private var editingLabel = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Text("在圖片上拖曳框出要遮蓋的關鍵字（共 \(occlusions.count) 個遮罩）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal)

                TextField("下一個遮罩提示標籤（選填，例如：粒線體）", text: $editingLabel)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)

                GeometryReader { geo in
                    let fitted = ImageAspectFitLayout.imageFrame(imageSize: image.size, in: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: fitted.width, height: fitted.height)
                            .position(x: fitted.midX, y: fitted.midY)

                        ForEach(occlusions) { rect in
                            let box = rect.rect(in: fitted.size)
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.accentColor.opacity(0.68))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(Color.white, lineWidth: 1.5)
                                    }
                                    .overlay {
                                        Text(rect.label.isEmpty ? "遮罩" : rect.label)
                                            .font(.caption2.bold())
                                            .foregroundStyle(.white)
                                    }

                                Button {
                                    occlusions.removeAll { $0.id == rect.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white, YanTheme.coralAlert)
                                }
                                .offset(x: 6, y: -6)
                            }
                            .frame(width: box.width, height: box.height)
                            .position(x: fitted.minX + box.midX, y: fitted.minY + box.midY)
                        }

                        if let start = draftStart, let current = draftCurrent {
                            let dragRect = normalizedDragRect(from: start, to: current, in: fitted)
                            let box = dragRect.rect(in: fitted.size)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(YanTheme.apricotWarm.opacity(0.35))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(YanTheme.apricotWarm, lineWidth: 2))
                                .frame(width: box.width, height: box.height)
                                .position(x: fitted.minX + box.midX, y: fitted.minY + box.midY)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                if draftStart == nil { draftStart = value.startLocation }
                                draftCurrent = value.location
                            }
                            .onEnded { value in
                                let rect = normalizedDragRect(
                                    from: value.startLocation,
                                    to: value.location,
                                    in: fitted
                                )
                                let trimmedLabel = editingLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                                occlusions.append(
                                    OcclusionRect(
                                        x: rect.x,
                                        y: rect.y,
                                        width: rect.width,
                                        height: rect.height,
                                        label: trimmedLabel
                                    ).clamped()
                                )
                                draftStart = nil
                                draftCurrent = nil
                                editingLabel = ""
                            }
                    )
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                if !occlusions.isEmpty {
                    Button("清除所有遮罩", role: .destructive) {
                        occlusions.removeAll()
                    }
                    .font(.subheadline)
                }
            }
            .navigationTitle("圖片遮罩挖空")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func normalizedDragRect(from start: CGPoint, to end: CGPoint, in fitted: CGRect) -> OcclusionRect {
        let minX = min(start.x, end.x)
        let maxX = max(start.x, end.x)
        let minY = min(start.y, end.y)
        let maxY = max(start.y, end.y)

        let relX = (minX - fitted.minX) / max(fitted.width, 1)
        let relY = (minY - fitted.minY) / max(fitted.height, 1)
        let relW = (maxX - minX) / max(fitted.width, 1)
        let relH = (maxY - minY) / max(fitted.height, 1)

        return OcclusionRect(x: relX, y: relY, width: relW, height: relH).clamped()
    }
}
