import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b, a: UInt64
        switch cleaned.count {
        case 3:
            (r, g, b, a) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17, 255)
        case 6:
            (r, g, b, a) = (int >> 16, int >> 8 & 0xFF, int & 0xFF, 255)
        case 8:
            (r, g, b, a) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b, a) = (68, 99, 242, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

enum YanPalette {
    static let swatches: [(name: String, hex: String)] = [
        ("藍寶石", "#4463F2"),
        ("翡翠綠", "#10B981"),
        ("琥珀橘", "#F59E0B"),
        ("珊瑚紅", "#EF4444"),
        ("紫羅蘭", "#8B5CF6"),
        ("玫瑰粉", "#EC4899"),
        ("海洋青", "#06B6D4"),
        ("石板灰", "#64748B")
    ]

    static let folderIcons: [String] = [
        "folder.fill",
        "book.closed.fill",
        "graduationcap.fill",
        "globe.asia.australia.fill",
        "stethoscope",
        "laptopcomputer",
        "music.note",
        "star.fill"
    ]
}

struct SupportedLanguage: Identifiable, Hashable {
    let code: String
    let label: String

    var id: String { code }

    static let all: [SupportedLanguage] = [
        SupportedLanguage(code: "en-US", label: "英文 (US)"),
        SupportedLanguage(code: "zh-TW", label: "繁體中文"),
        SupportedLanguage(code: "ja-JP", label: "日文"),
        SupportedLanguage(code: "ko-KR", label: "韓文"),
        SupportedLanguage(code: "fr-FR", label: "法文"),
        SupportedLanguage(code: "de-DE", label: "德文"),
        SupportedLanguage(code: "es-ES", label: "西班牙文")
    ]

    static func label(for code: String) -> String {
        all.first(where: { $0.code == code })?.label ?? code
    }
}

// MARK: - Apple HIG Tactile Haptics

@MainActor
enum YanHaptics {
    static func flip() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    static func pageTurn() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.impactOccurred()
    }

    static func selection() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }

    static func success() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }

    static func warning() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
    }
}

// MARK: - Baymard Persistent Field Label & HIG 44x44 Touch Target

struct YanFormFieldLabel: View {
    let title: String
    var isOptional: Bool = false
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                if isOptional {
                    Text("選填")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.14))
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct YanHitIconButton<LabelContent: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> LabelContent

    var body: some View {
        Button(action: action) {
            label()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
