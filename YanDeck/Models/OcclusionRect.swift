import Foundation
import CoreGraphics

/// Normalized rectangle (0.0...1.0) representing an occlusion mask over a flashcard image.
struct OcclusionRect: Codable, Identifiable, Hashable {
    var id: UUID
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var label: String

    init(
        id: UUID = UUID(),
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        label: String = ""
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.label = label
    }

    /// Clamps coordinates to the normalized [0, 1] range while preserving minimum positive size.
    func clamped(minSize: Double = 0.03) -> OcclusionRect {
        let clampedX = min(max(x, 0.0), 1.0 - minSize)
        let clampedY = min(max(y, 0.0), 1.0 - minSize)
        let clampedW = min(max(width, minSize), 1.0 - clampedX)
        let clampedH = min(max(height, minSize), 1.0 - clampedY)
        return OcclusionRect(
            id: id,
            x: clampedX,
            y: clampedY,
            width: clampedW,
            height: clampedH,
            label: label
        )
    }

    func rect(in size: CGSize) -> CGRect {
        CGRect(
            x: x * size.width,
            y: y * size.height,
            width: width * size.width,
            height: height * size.height
        )
    }
}

enum MasteryLevel: Int, Codable, CaseIterable, Identifiable {
    case unlearned = 0
    case learning = 1
    case mastered = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .unlearned: return "未學"
        case .learning: return "學習中"
        case .mastered: return "已熟記"
        }
    }
}
