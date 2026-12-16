import SwiftUI
import UIKit

/// Calculates the exact aspect-fitted frame of an image inside a container so normalized occlusion coordinates align across devices.
enum ImageAspectFitLayout {
    static func imageFrame(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return CGRect(origin: .zero, size: containerSize)
        }
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let fittedWidth = imageSize.width * scale
        let fittedHeight = imageSize.height * scale
        let originX = (containerSize.width - fittedWidth) / 2
        let originY = (containerSize.height - fittedHeight) / 2
        return CGRect(x: originX, y: originY, width: fittedWidth, height: fittedHeight)
    }
}

struct OccludedImageView: View {
    let image: UIImage
    let occlusions: [OcclusionRect]
    let revealAll: Bool
    var focusedOcclusionID: UUID? = nil

    @State private var peekedIDs: Set<UUID> = []

    var body: some View {
        GeometryReader { geo in
            let fitted = ImageAspectFitLayout.imageFrame(imageSize: image.size, in: geo.size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: fitted.width, height: fitted.height)
                    .position(x: fitted.midX, y: fitted.midY)

                ForEach(occlusions) { rect in
                    let isFocused = focusedOcclusionID == rect.id
                    let isRevealed = revealAll && (focusedOcclusionID == nil || isFocused)
                    let isPeeked = peekedIDs.contains(rect.id)
                    let showUnderlying = isRevealed || isPeeked
                    let box = rect.rect(in: fitted.size)

                    let fillColor: Color = {
                        if showUnderlying {
                            return isFocused ? YanTheme.champagneGold.opacity(0.14) : YanTheme.brandRose.opacity(0.10)
                        }
                        if isFocused {
                            return YanTheme.champagneGold.opacity(0.95)
                        }
                        return focusedOcclusionID == nil ? YanTheme.brandRose.opacity(0.92) : YanTheme.mauveAccent.opacity(0.90)
                    }()

                    let strokeColor: Color = {
                        if isFocused { return YanTheme.brandRose }
                        return focusedOcclusionID == nil ? YanTheme.brandRose : YanTheme.mauveAccent
                    }()

                    RoundedRectangle(cornerRadius: 6)
                        .fill(fillColor)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(strokeColor, style: StrokeStyle(lineWidth: isFocused ? 2.5 : 1.5))
                        }
                        .overlay {
                            if !showUnderlying {
                                Text(isFocused ? "？考此處" : (focusedOcclusionID == nil ? (rect.label.isEmpty ? "?" : rect.label) : "—"))
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .padding(.horizontal, 4)
                            }
                        }
                        .frame(width: box.width, height: box.height)
                        .position(x: fitted.minX + box.midX, y: fitted.minY + box.midY)
                        .onTapGesture {
                            guard !revealAll else { return }
                            if peekedIDs.contains(rect.id) {
                                peekedIDs.remove(rect.id)
                            } else {
                                peekedIDs.insert(rect.id)
                            }
                        }
                }
            }
        }
    }
}
