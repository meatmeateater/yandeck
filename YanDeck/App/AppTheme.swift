import SwiftUI
import UIKit

// MARK: - Hex Color Helpers

extension UIColor {
    convenience init(hex: String) {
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
            (r, g, b, a) = (200, 82, 120, 255)
        }
        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

// MARK: - Analogous Rose-Mauve-Plum Color Theory Theme

enum YanTheme {
    static func adaptive(light: String, dark: String) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }

    // 60% Canvas Backgrounds (Light: Soft Sakura Mist Pink | Dark: Deep Velvet Plum)
    static let canvasTop = adaptive(light: "#FDF1F5", dark: "#1B1329")
    static let canvasBottom = adaptive(light: "#F7E4EC", dark: "#120C1C")
    static let canvasGradient = LinearGradient(
        colors: [canvasTop, canvasBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // 30% Elevated Card & Surface Layers
    static let cardSurface = adaptive(light: "#FFFBFD", dark: "#251B36")
    static let softSurface = adaptive(light: "#F5E1E9", dark: "#33254A")
    static let border = adaptive(light: "#EAD0DA", dark: "#463464")

    // Typography
    static let ink = adaptive(light: "#2E1B24", dark: "#F6EEFA")
    static let mutedInk = adaptive(light: "#7A5B6A", dark: "#B8A4C7")

    // 10% Analogous & Warm Split Accents (Zero jarring Blue + Green)
    static let brandRose = adaptive(light: "#C85278", dark: "#E882A4")
    static let berrySuccess = adaptive(light: "#A63D63", dark: "#DF6C92")
    static let mauveAccent = adaptive(light: "#8B5897", dark: "#BD8CD0")
    static let lavenderSlate = adaptive(light: "#6F5B8C", dark: "#A18CC2")
    static let apricotWarm = adaptive(light: "#C97A53", dark: "#EEA27B")
    static let champagneGold = adaptive(light: "#C4913A", dark: "#ECC26F")
    static let coralAlert = adaptive(light: "#C44D56", dark: "#EA7B84")
}

// MARK: - Curated Folder & Tag Palette

enum YanPalette {
    static let swatches: [(name: String, hex: String)] = [
        ("玫瑰粉", "#C85278"),
        ("紫羅蘭藕", "#8B5897"),
        ("莓果酒紅", "#A63D63"),
        ("煙燻薰衣草", "#6F5B8C"),
        ("暖杏珊瑚", "#C97A53"),
        ("香檳金", "#C4913A"),
        ("陶土茜紅", "#C44D56"),
        ("可可棕", "#7C5863")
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

// MARK: - Unified Crisp Button Styles & Page Background

struct YanPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.84)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isEnabled ? YanTheme.brandRose : YanTheme.brandRose.opacity(0.35))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct YanSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fillsWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.84)
            .foregroundStyle(isEnabled ? YanTheme.brandRose : YanTheme.mutedInk)
            .padding(.horizontal, 14)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(YanTheme.softSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(YanTheme.border, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct YanPagePillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var isHighlighted: Bool = false
    var highlightColor: Color = YanTheme.brandRose

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                Capsule()
                    .fill(isHighlighted ? highlightColor.opacity(0.18) : YanTheme.cardSurface)
            )
            .overlay(
                Capsule()
                    .stroke(isHighlighted ? highlightColor.opacity(0.5) : YanTheme.border, lineWidth: 1)
            )
            .foregroundStyle(
                !isEnabled ? YanTheme.mutedInk.opacity(0.45) :
                (isHighlighted ? highlightColor : YanTheme.ink)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct YanOptionChoiceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension View {
    func yanPageBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(YanTheme.canvasGradient.ignoresSafeArea())
    }
}

// MARK: - Apple HIG Tactile Haptics (reused generators for zero tap overhead)

@MainActor
enum YanHaptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    static func flip() {
        lightImpact.impactOccurred()
    }

    static func pageTurn() {
        softImpact.impactOccurred()
    }

    static func selection() {
        selectionGenerator.selectionChanged()
    }

    static func success() {
        notificationGenerator.notificationOccurred(.success)
    }

    static func warning() {
        notificationGenerator.notificationOccurred(.warning)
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
                    .foregroundStyle(YanTheme.ink)
                if isOptional {
                    Text("選填")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(YanTheme.softSurface)
                        .foregroundStyle(YanTheme.mutedInk)
                        .clipShape(Capsule())
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(YanTheme.mutedInk)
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

// MARK: - Shared 3-Segment Practice Progress Bar

struct YanPracticeProgressBar: View {
    let mastered: Int
    let learning: Int
    let total: Int
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { proxy in
            let safeTotal = max(total, 1)
            let masteredRatio = min(max(Double(mastered) / Double(safeTotal), 0), 1)
            let learningRatio = min(max(Double(learning) / Double(safeTotal), 0), max(0, 1 - masteredRatio))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(YanTheme.softSurface)

                HStack(spacing: 0) {
                    if masteredRatio > 0 {
                        Rectangle()
                            .fill(YanTheme.berrySuccess)
                            .frame(width: proxy.size.width * masteredRatio)
                    }
                    if learningRatio > 0 {
                        Rectangle()
                            .fill(YanTheme.apricotWarm)
                            .frame(width: proxy.size.width * learningRatio)
                    }
                    Spacer(minLength: 0)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .accessibilityLabel("練習進度：已熟記 \(mastered) 張，練習中 \(learning) 張，共 \(total) 張")
    }
}
