import Foundation
import SwiftData
import UIKit

enum StarterDeckSeeder {
    private static let seededKey = "yandeck.didSeedStarterDeck.v1"
    private static let upgradedVisualsKey = "yandeck.didUpgradeStarterVisuals.v2"
    private static let upgradedPaletteKey = "yandeck.didUpgradePalette.v3"
    private static let fixedCellOcclusionsKey = "yandeck.didFixCellOcclusions.v4"
    private static let seededBuiltInTOEICKey = "yandeck.didSeedBuiltInTOEIC.v1"

    static let alignedCellDiagramOcclusions: [OcclusionRect] = [
        OcclusionRect(x: 0.355, y: 0.295, width: 0.290, height: 0.160, label: "細胞核"),
        OcclusionRect(x: 0.130, y: 0.558, width: 0.315, height: 0.162, label: "粒線體"),
        OcclusionRect(x: 0.555, y: 0.577, width: 0.315, height: 0.162, label: "高基氏體")
    ]

    static func runStartupTasksIfNeeded(context: ModelContext, userDefaults: UserDefaults = .standard) {
        seedIfNeeded(context: context)
        upgradeStarterVisualsIfNeeded(context: context)
        upgradePaletteIfNeeded(context: context)
        upgradeCellDiagramOcclusionsIfNeeded(context: context, userDefaults: userDefaults)
        seedBuiltInTOEICDecksIfNeeded(context: context, userDefaults: userDefaults)
    }

    static func seedIfNeeded(context: ModelContext) {
        let alreadySeeded = UserDefaults.standard.bool(forKey: seededKey)
        let existingSets = (try? context.fetchCount(FetchDescriptor<StudySet>())) ?? 0
        guard !alreadySeeded && existingSets == 0 else { return }

        let folder = Folder(name: "示範學習庫", colorHex: "#C85278", iconName: "graduationcap.fill")
        let tagStarter = Tag(name: "入門範例", colorHex: "#8B5897")
        let tagPhoto = Tag(name: "圖文遮罩", colorHex: "#C97A53")
        context.insert(folder)
        context.insert(tagStarter)
        context.insert(tagPhoto)

        let starterSet = StudySet(
            title: "生物細胞與高頻單字（示範組）",
            summary: "內建照片與英文單字同框示範卡，支援左滑下一張、右滑上一張與 3D 翻面。",
            frontLang: "en-US",
            backLang: "zh-TW",
            folder: folder,
            tags: [tagStarter, tagPhoto]
        )
        context.insert(starterSet)

        let diagramFileName = try? MediaStore.shared.saveImage(renderSampleCellDiagram())
        let mitoFileName = try? MediaStore.shared.saveImage(renderMitochondriaCardImage())
        let photoFileName = try? MediaStore.shared.saveImage(renderPhotosynthesisCardImage())
        let ephemeralFileName = try? MediaStore.shared.saveImage(renderEphemeralCardImage())

        let diagramOcclusions = alignedCellDiagramOcclusions

        let sampleCards: [(String, String, String, String?, [OcclusionRect], Bool)] = [
            (
                "Mitochondria",
                "粒線體（細胞的能量工廠，負責產生 ATP）",
                "Mitochondria convert nutrients into cellular energy.",
                mitoFileName,
                [],
                true
            ),
            (
                "Eukaryotic Cell Diagram",
                "真核細胞構造圖：細胞核 (Nucleus)、粒線體 (Mitochondria)、高基氏體 (Golgi Apparatus)",
                "點選卡片上的玫瑰遮罩即可偷看提示，翻到背面可揭曉完整標籤。",
                diagramFileName,
                diagramOcclusions,
                true
            ),
            (
                "Photosynthesis",
                "光合作用（植物將光能轉化為化學能的過程）",
                "Chloroplasts carry out photosynthesis in plant cells.",
                photoFileName,
                [],
                false
            ),
            (
                "Ephemeral",
                "短暫的、轉瞬即逝的",
                "Cherry blossoms are famous for their ephemeral beauty.",
                ephemeralFileName,
                [],
                false
            ),
            (
                "Ubiquitous",
                "無所不在的、普遍存在的",
                "Smartphones have become ubiquitous in modern daily life.",
                nil,
                [],
                false
            ),
            (
                "Resilient",
                "有韌性的、能迅速復原的",
                "A resilient memory system relies on spaced repetition.",
                nil,
                [],
                false
            )
        ]

        for (idx, item) in sampleCards.enumerated() {
            let card = Flashcard(
                term: item.0,
                definition: item.1,
                notes: item.2,
                sortOrder: idx,
                isStarred: item.5,
                frontImageFile: item.3,
                occlusions: item.4,
                studySet: starterSet
            )
            context.insert(card)
            starterSet.cards.append(card)
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: seededKey)
        UserDefaults.standard.set(true, forKey: upgradedVisualsKey)
        UserDefaults.standard.set(true, forKey: upgradedPaletteKey)
        UserDefaults.standard.set(true, forKey: fixedCellOcclusionsKey)
    }

    static func upgradeCellDiagramOcclusionsIfNeeded(
        context: ModelContext,
        userDefaults: UserDefaults = .standard
    ) {
        guard !userDefaults.bool(forKey: fixedCellOcclusionsKey) else { return }

        let allCards = (try? context.fetch(FetchDescriptor<Flashcard>())) ?? []
        var didModify = false
        for card in allCards where card.term.trimmingCharacters(in: .whitespacesAndNewlines) == "Eukaryotic Cell Diagram" {
            card.occlusions = alignedCellDiagramOcclusions
            didModify = true
        }
        if didModify {
            try? context.save()
        }
        userDefaults.set(true, forKey: fixedCellOcclusionsKey)
    }

    static func seedBuiltInTOEICDecksIfNeeded(
        context: ModelContext,
        userDefaults: UserDefaults = .standard
    ) {
        guard !userDefaults.bool(forKey: seededBuiltInTOEICKey) else { return }

        let existingSets = (try? context.fetch(FetchDescriptor<StudySet>())) ?? []
        let existingTitles = Set(existingSets.map(\.title))
        var insertedAny = false

        for deck in BuiltInTOEICVocabulary.allDecks where !existingTitles.contains(deck.title) {
            if (try? CuratedDeckCatalog.importPack(id: deck.id, into: context, saveAfterImport: false)) != nil {
                insertedAny = true
            }
        }

        if insertedAny {
            try? context.save()
        }
        userDefaults.set(true, forKey: seededBuiltInTOEICKey)
    }

    static func upgradeStarterVisualsIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: upgradedVisualsKey) else { return }

        let allCards = (try? context.fetch(FetchDescriptor<Flashcard>())) ?? []
        var didModify = false

        for card in allCards where card.frontImageFile == nil {
            switch card.term.trimmingCharacters(in: .whitespacesAndNewlines) {
            case "Mitochondria":
                if let file = try? MediaStore.shared.saveImage(renderMitochondriaCardImage()) {
                    card.frontImageFile = file
                    card.sortOrder = min(card.sortOrder, 0)
                    didModify = true
                }
            case "Photosynthesis":
                if let file = try? MediaStore.shared.saveImage(renderPhotosynthesisCardImage()) {
                    card.frontImageFile = file
                    didModify = true
                }
            case "Ephemeral":
                if let file = try? MediaStore.shared.saveImage(renderEphemeralCardImage()) {
                    card.frontImageFile = file
                    didModify = true
                }
            default:
                break
            }
        }

        if didModify {
            try? context.save()
        }
        UserDefaults.standard.set(true, forKey: upgradedVisualsKey)
    }

    static func upgradePaletteIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: upgradedPaletteKey) else { return }

        let folders = (try? context.fetch(FetchDescriptor<Folder>())) ?? []
        for folder in folders where folder.colorHex == "#4463F2" {
            folder.colorHex = "#C85278"
        }

        let tags = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        for tag in tags {
            if tag.colorHex == "#10B981" {
                tag.colorHex = "#8B5897"
            } else if tag.colorHex == "#4463F2" {
                tag.colorHex = "#C85278"
            } else if tag.colorHex == "#8B5CF6" {
                tag.colorHex = "#C97A53"
            }
        }

        let cards = (try? context.fetch(FetchDescriptor<Flashcard>())) ?? []
        for card in cards {
            switch card.term.trimmingCharacters(in: .whitespacesAndNewlines) {
            case "Eukaryotic Cell Diagram":
                if let newFile = try? MediaStore.shared.saveImage(renderSampleCellDiagram()) {
                    MediaStore.shared.deleteMedia(fileName: card.frontImageFile)
                    card.frontImageFile = newFile
                }
            case "Photosynthesis":
                if let newFile = try? MediaStore.shared.saveImage(renderPhotosynthesisCardImage()) {
                    MediaStore.shared.deleteMedia(fileName: card.frontImageFile)
                    card.frontImageFile = newFile
                }
            default:
                break
            }
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: upgradedPaletteKey)
    }

    private static func renderSampleCellDiagram() -> UIImage {
        let size = CGSize(width: 800, height: 520)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let membraneFill = UIColor(hex: "#F5E1E9")
            let membraneStroke = UIColor(hex: "#C85278")
            membraneFill.setFill()
            membraneStroke.setStroke()
            let cellRect = CGRect(x: 60, y: 40, width: 680, height: 440)
            let cellPath = UIBezierPath(roundedRect: cellRect, cornerRadius: 120)
            cellPath.fill()
            cellPath.lineWidth = 6
            cellPath.stroke()

            UIColor(hex: "#8B5897").withAlphaComponent(0.24).setFill()
            UIColor(hex: "#8B5897").setStroke()
            let nucleus = UIBezierPath(ovalIn: CGRect(x: 290, y: 120, width: 220, height: 150))
            nucleus.fill()
            nucleus.lineWidth = 4
            nucleus.stroke()

            UIColor(hex: "#C97A53").withAlphaComponent(0.28).setFill()
            UIColor(hex: "#C97A53").setStroke()
            let mito = UIBezierPath(roundedRect: CGRect(x: 110, y: 295, width: 240, height: 75), cornerRadius: 36)
            mito.fill()
            mito.lineWidth = 4
            mito.stroke()

            UIColor(hex: "#A63D63").withAlphaComponent(0.25).setFill()
            UIColor(hex: "#A63D63").setStroke()
            let golgi = UIBezierPath(roundedRect: CGRect(x: 450, y: 305, width: 240, height: 75), cornerRadius: 30)
            golgi.fill()
            golgi.lineWidth = 4
            golgi.stroke()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 27),
                .foregroundColor: UIColor(hex: "#2E1B24")
            ]
            let drawCentered: (String, CGRect) -> Void = { text, rect in
                let str = NSString(string: text)
                let textSize = str.size(withAttributes: attrs)
                let pt = CGPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2)
                str.draw(at: pt, withAttributes: attrs)
            }

            drawCentered("Nucleus 細胞核", CGRect(x: 290, y: 120, width: 220, height: 150))
            drawCentered("Mitochondria 粒線體", CGRect(x: 110, y: 295, width: 240, height: 75))
            drawCentered("Golgi 高基氏體", CGRect(x: 450, y: 305, width: 240, height: 75))
        }
    }

    private static func renderMitochondriaCardImage() -> UIImage {
        let size = CGSize(width: 720, height: 420)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let outer = UIBezierPath(roundedRect: CGRect(x: 110, y: 95, width: 500, height: 230), cornerRadius: 115)
            UIColor(hex: "#C97A53").withAlphaComponent(0.24).setFill()
            UIColor(hex: "#C97A53").setStroke()
            outer.lineWidth = 8
            outer.fill()
            outer.stroke()

            let cristae = UIBezierPath()
            cristae.move(to: CGPoint(x: 170, y: 210))
            cristae.addCurve(to: CGPoint(x: 260, y: 155), controlPoint1: CGPoint(x: 200, y: 140), controlPoint2: CGPoint(x: 235, y: 255))
            cristae.addCurve(to: CGPoint(x: 360, y: 260), controlPoint1: CGPoint(x: 290, y: 110), controlPoint2: CGPoint(x: 325, y: 295))
            cristae.addCurve(to: CGPoint(x: 460, y: 165), controlPoint1: CGPoint(x: 395, y: 140), controlPoint2: CGPoint(x: 430, y: 265))
            cristae.addCurve(to: CGPoint(x: 550, y: 210), controlPoint1: CGPoint(x: 490, y: 120), controlPoint2: CGPoint(x: 525, y: 250))
            UIColor(hex: "#A63D63").setStroke()
            cristae.lineWidth = 7
            cristae.stroke()

            let badge = NSString(string: "ATP Powerhouse")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor(hex: "#A63D63")
            ]
            let s = badge.size(withAttributes: attrs)
            badge.draw(at: CGPoint(x: (size.width - s.width) / 2, y: 348), withAttributes: attrs)
        }
    }

    private static func renderPhotosynthesisCardImage() -> UIImage {
        let size = CGSize(width: 720, height: 420)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let sun = UIBezierPath(ovalIn: CGRect(x: 90, y: 65, width: 110, height: 110))
            UIColor(hex: "#C4913A").withAlphaComponent(0.85).setFill()
            sun.fill()

            let leaf = UIBezierPath()
            leaf.move(to: CGPoint(x: 250, y: 310))
            leaf.addQuadCurve(to: CGPoint(x: 580, y: 130), controlPoint: CGPoint(x: 320, y: 80))
            leaf.addQuadCurve(to: CGPoint(x: 250, y: 310), controlPoint: CGPoint(x: 520, y: 330))
            UIColor(hex: "#8B5897").withAlphaComponent(0.65).setFill()
            leaf.fill()

            let vein = UIBezierPath()
            vein.move(to: CGPoint(x: 250, y: 310))
            vein.addLine(to: CGPoint(x: 540, y: 155))
            UIColor.white.withAlphaComponent(0.85).setStroke()
            vein.lineWidth = 5
            vein.stroke()

            let label = NSString(string: "Light + CO₂ → Energy")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 26, weight: .semibold),
                .foregroundColor: UIColor(hex: "#8B5897")
            ]
            let s = label.size(withAttributes: attrs)
            label.draw(at: CGPoint(x: (size.width - s.width) / 2, y: 350), withAttributes: attrs)
        }
    }

    private static func renderEphemeralCardImage() -> UIImage {
        let size = CGSize(width: 720, height: 420)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let centers: [CGPoint] = [
                CGPoint(x: 240, y: 160),
                CGPoint(x: 380, y: 120),
                CGPoint(x: 480, y: 210),
                CGPoint(x: 320, y: 260),
                CGPoint(x: 210, y: 280)
            ]
            UIColor(hex: "#C85278").withAlphaComponent(0.55).setFill()
            for pt in centers {
                let petal = UIBezierPath(ovalIn: CGRect(x: pt.x - 36, y: pt.y - 20, width: 72, height: 40))
                petal.fill()
            }

            let caption = NSString(string: "Sakura · Brief Moment")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 26, weight: .semibold),
                .foregroundColor: UIColor(hex: "#C85278")
            ]
            let s = caption.size(withAttributes: attrs)
            caption.draw(at: CGPoint(x: (size.width - s.width) / 2, y: 345), withAttributes: attrs)
        }
    }
}
