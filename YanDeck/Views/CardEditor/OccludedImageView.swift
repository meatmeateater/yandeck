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
                    let isRevealed = revealAll || peekedIDs.contains(rect.id)
                    let box = rect.rect(in: fitted.size)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isRevealed ? Color.accentColor.opacity(0.12) : Color.accentColor.opacity(0.92))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: isRevealed ? 1.5 : 2))
                        }
                        .overlay {
                            if !isRevealed {
                                Text(rect.label.isEmpty ? "?" : rect.label)
                                    .font(.caption.bold())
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
