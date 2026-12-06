import Foundation
import SwiftData
import UIKit

enum StarterDeckSeeder {
    private static let seededKey = "yandeck.didSeedStarterDeck.v1"

    static func seedIfNeeded(context: ModelContext) {
        let alreadySeeded = UserDefaults.standard.bool(forKey: seededKey)
        let existingSets = (try? context.fetchCount(FetchDescriptor<StudySet>())) ?? 0
        guard !alreadySeeded && existingSets == 0 else { return }

        let folder = Folder(name: "示範學習庫", colorHex: "#4463F2", iconName: "graduationcap.fill")
        let tagStarter = Tag(name: "入門範例", colorHex: "#10B981")
        let tagPhoto = Tag(name: "圖文遮罩", colorHex: "#8B5CF6")
        context.insert(folder)
        context.insert(tagStarter)
        context.insert(tagPhoto)

        let starterSet = StudySet(
            title: "生物細胞與高頻單字（示範組）",
            summary: "內建照片遮罩卡與圖文範例，可直接體驗翻卡、選擇題、拼寫、配對、小考與語音朗讀。",
            frontLang: "en-US",
            backLang: "zh-TW",
            folder: folder,
            tags: [tagStarter, tagPhoto]
        )
        context.insert(starterSet)

        let diagramFileName = try? MediaStore.shared.saveImage(renderSampleCellDiagram())
        let diagramOcclusions = [
            OcclusionRect(x: 0.36, y: 0.25, width: 0.28, height: 0.14, label: "細胞核"),
            OcclusionRect(x: 0.14, y: 0.58, width: 0.30, height: 0.12, label: "粒線體"),
            OcclusionRect(x: 0.56, y: 0.60, width: 0.30, height: 0.12, label: "高基氏體")
        ]

        let sampleCards: [(String, String, String, String?, [OcclusionRect], Bool)] = [
            (
                "Eukaryotic Cell Diagram",
                "真核細胞構造圖：細胞核 (Nucleus)、粒線體 (Mitochondria)、高基氏體 (Golgi Apparatus)",
                "點選卡片上的藍色遮罩即可偷看提示，翻到背面可揭曉完整標籤。",
                diagramFileName,
                diagramOcclusions,
                true
            ),
            (
                "Mitochondria",
                "粒線體（細胞的能量工廠，負責產生 ATP）",
                "Mitochondria convert nutrients into cellular energy.",
                nil,
                [],
                true
            ),
            (
                "Photosynthesis",
                "光合作用（植物將光能轉化為化學能的過程）",
                "Chloroplasts carry out photosynthesis in plant cells.",
                nil,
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
            ),
            (
                "Ephemeral",
                "短暫的、轉瞬即逝的",
                "Cherry blossoms are famous for their ephemeral beauty.",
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
    }

    private static func renderSampleCellDiagram() -> UIImage {
        let size = CGSize(width: 800, height: 520)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor.systemGroupedBackground.setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Outer membrane
            UIColor.systemTeal.withAlphaComponent(0.18).setFill()
            UIColor.systemTeal.setStroke()
            let cellRect = CGRect(x: 60, y: 40, width: 680, height: 440)
            let cellPath = UIBezierPath(roundedRect: cellRect, cornerRadius: 120)
            cellPath.fill()
            cellPath.lineWidth = 6
            cellPath.stroke()

            // Nucleus
            UIColor.systemIndigo.withAlphaComponent(0.3).setFill()
            UIColor.systemIndigo.setStroke()
            let nucleus = UIBezierPath(ovalIn: CGRect(x: 290, y: 120, width: 220, height: 150))
            nucleus.fill()
            nucleus.lineWidth = 4
            nucleus.stroke()

            // Mitochondria
            UIColor.systemOrange.withAlphaComponent(0.35).setFill()
            UIColor.systemOrange.setStroke()
            let mito = UIBezierPath(roundedRect: CGRect(x: 110, y: 295, width: 240, height: 75), cornerRadius: 36)
            mito.fill()
            mito.lineWidth = 4
            mito.stroke()

            // Golgi
            UIColor.systemPurple.withAlphaComponent(0.35).setFill()
            UIColor.systemPurple.setStroke()
            let golgi = UIBezierPath(roundedRect: CGRect(x: 450, y: 305, width: 240, height: 75), cornerRadius: 30)
            golgi.fill()
            golgi.lineWidth = 4
            golgi.stroke()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 30),
                .foregroundColor: UIColor.label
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
}
