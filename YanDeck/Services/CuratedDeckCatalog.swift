import Foundation
import SwiftData
import UIKit

struct CuratedPackInfo: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let category: String
    let cardCount: Int
    let tags: [String]
    let accentHex: String
}

enum CuratedDeckCatalog {
    static let allPacks: [CuratedPackInfo] = BuiltInTOEICVocabulary.allDecks.map { deck in
        CuratedPackInfo(
            id: deck.id,
            title: deck.title,
            subtitle: deck.subtitle,
            category: BuiltInTOEICVocabulary.folderName,
            cardCount: deck.entries.count,
            tags: ["多益高頻", deck.tagName],
            accentHex: deck.accentHex
        )
    } + [
        CuratedPackInfo(
            id: "medical-roots-anatomy",
            title: "醫學核心字根與臨床解剖圖譜",
            subtitle: "含心臟四腔室與神經元「逐框遮罩」向量解剖圖，以及 12 個希臘／拉丁字根拆解詞條。",
            category: "醫學專科",
            cardCount: 14,
            tags: ["解剖遮罩", "醫學字根"],
            accentHex: "#8B5897"
        ),
        CuratedPackInfo(
            id: "academic-core",
            title: "學術與論文閱讀高頻詞",
            subtitle: "精選英文教科書與期刊常見抽象動詞與形容詞，搭配完整語境例句。",
            category: "學術閱讀",
            cardCount: 12,
            tags: ["教科書閱讀", "高頻核心"],
            accentHex: "#C97A53"
        )
    ]

    @discardableResult
    static func importPack(
        id: String,
        into context: ModelContext,
        mediaStore: MediaStore = .shared,
        saveAfterImport: Bool = true
    ) throws -> StudySet {
        guard let info = allPacks.first(where: { $0.id == id }) else {
            throw DeckPackageError.invalidArchive
        }

        let existingFolders = (try? context.fetch(FetchDescriptor<Folder>())) ?? []
        let folder: Folder
        if let found = existingFolders.first(where: { $0.name == info.category }) {
            folder = found
        } else {
            folder = Folder(name: info.category, colorHex: info.accentHex, iconName: id == "medical-roots-anatomy" ? "stethoscope" : "book.closed.fill")
            context.insert(folder)
        }

        let existingTags = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        var linkedTags: [Tag] = []
        for tagName in info.tags {
            if let existing = existingTags.first(where: { $0.name == tagName }) {
                linkedTags.append(existing)
            } else {
                let tag = Tag(name: tagName, colorHex: info.accentHex)
                context.insert(tag)
                linkedTags.append(tag)
            }
        }

        let studySet = StudySet(
            title: info.title,
            summary: info.subtitle,
            frontLang: "en-US",
            backLang: "zh-TW",
            folder: folder,
            tags: linkedTags
        )
        context.insert(studySet)

        if let toeicDeck = BuiltInTOEICVocabulary.allDecks.first(where: { $0.id == id }) {
            insertBuiltInTOEICCards(from: toeicDeck, into: studySet, context: context)
        } else {
            switch id {
            case "medical-roots-anatomy":
                insertMedicalCards(into: studySet, context: context, mediaStore: mediaStore)
            default:
                insertAcademicCards(into: studySet, context: context)
            }
        }

        if saveAfterImport {
            try context.save()
        }
        return studySet
    }

    private static func insertBuiltInTOEICCards(
        from deck: BuiltInTOEICDeck,
        into studySet: StudySet,
        context: ModelContext
    ) {
        for (idx, entry) in deck.entries.enumerated() {
            let card = Flashcard(
                term: entry.term,
                definition: entry.definition,
                notes: entry.exampleSentence,
                sortOrder: idx,
                phoneticOrMorphology: entry.posAndUsage,
                studySet: studySet
            )
            context.insert(card)
            studySet.cards.append(card)
        }
    }

    private static func insertMedicalCards(into studySet: StudySet, context: ModelContext, mediaStore: MediaStore) {
        let heartFile = try? mediaStore.saveImage(renderHeartChambersDiagram())
        let heartOcclusions = [
            OcclusionRect(x: 0.135, y: 0.212, width: 0.310, height: 0.192, label: "右心房 RA"),
            OcclusionRect(x: 0.555, y: 0.212, width: 0.310, height: 0.192, label: "左心房 LA"),
            OcclusionRect(x: 0.135, y: 0.554, width: 0.310, height: 0.212, label: "右心室 RV"),
            OcclusionRect(x: 0.555, y: 0.554, width: 0.310, height: 0.212, label: "左心室 LV")
        ]

        let neuronFile = try? mediaStore.saveImage(renderNeuronDiagram())
        let neuronOcclusions = [
            OcclusionRect(x: 0.10, y: 0.24, width: 0.26, height: 0.20, label: "樹突 Dendrite"),
            OcclusionRect(x: 0.36, y: 0.54, width: 0.28, height: 0.16, label: "髓鞘 Myelin Sheath"),
            OcclusionRect(x: 0.68, y: 0.28, width: 0.24, height: 0.22, label: "軸突末梢 Terminal")
        ]

        let heartCard = Flashcard(
            term: "Heart Chambers & Flow",
            definition: "心臟四腔室構造：右心房 (RA) → 右心室 (RV) → 肺循環 → 左心房 (LA) → 左心室 (LV)",
            notes: "口訣：解剖圖左右與患者身體對應，畫面左側為右心（缺氧血）、右側為左心（充氧血）。",
            sortOrder: 0,
            isStarred: true,
            frontImageFile: heartFile,
            occlusions: heartOcclusions,
            phoneticOrMorphology: "解剖圖譜 · Hide All, Guess One",
            studySet: studySet
        )
        context.insert(heartCard)
        studySet.cards.append(heartCard)

        let neuronCard = Flashcard(
            term: "Neuron Signal Transmission",
            definition: "神經元傳導構造：樹突接收訊號 → 細胞本體 → 髓鞘跳躍傳導 → 軸突末梢釋放神經傳導物質",
            notes: "Myelin sheath 髓鞘可大幅提升動作電位傳導速度。",
            sortOrder: 1,
            isStarred: true,
            frontImageFile: neuronFile,
            occlusions: neuronOcclusions,
            phoneticOrMorphology: "神經解剖圖譜 · 3 個遮罩",
            studySet: studySet
        )
        context.insert(neuronCard)
        studySet.cards.append(neuronCard)

        let medicalTerms: [(String, String, String)] = [
            ("Pericarditis", "心包膜炎（心臟外層包膜發炎，常伴隨尖銳胸痛）", "Sharp pleuritic chest pain is a classic sign of acute pericarditis."),
            ("Hepatomegaly", "肝腫大（肝臟體積異常增大）", "Abdominal palpation revealed mild hepatomegaly below the costal margin."),
            ("Bradycardia", "心搏過緩（成人靜止心率低於每分鐘 60 次）", "Well-trained endurance athletes often exhibit resting sinus bradycardia."),
            ("Nephritis", "腎炎（腎臟腎絲球或腎小管發炎）", "Untreated streptococcal infections can occasionally lead to acute nephritis."),
            ("Cholecystectomy", "膽囊切除術（常用腹腔鏡微創手術進行）", "The patient recovered smoothly after undergoing a laparoscopic cholecystectomy."),
            ("Hypoglycemia", "低血糖症（血糖濃度低於正常生理範圍）", "Sweating and dizziness are early autonomic symptoms of hypoglycemia."),
            ("Osteoarthritis", "骨關節炎／退化性關節炎（關節軟骨磨損）", "Weight-bearing joints like the knees are commonly affected by osteoarthritis."),
            ("Dyspnea", "呼吸困難、喘促", "The patient presented to the emergency department with progressive dyspnea."),
            ("Thrombosis", "血栓形成（血管內形成血凝塊阻礙血流）", "Prolonged immobility during long flights increases the risk of deep vein thrombosis."),
            ("Neuropathy", "神經病變（常見於糖尿病併發周邊神經損傷）", "Chronic uncontrolled diabetes frequently causes peripheral neuropathy in the feet."),
            ("Hematology", "血液學（研究血液、造血器官及相關疾病的學科）", "Complete blood counts are fundamental diagnostic tools in clinical hematology."),
            ("Dermatitis", "皮膚炎（皮膚發炎反應，伴隨紅斑與搔癢）", "Avoidance of harsh fragrances helps prevent recurrent contact dermatitis.")
        ]

        for (offset, item) in medicalTerms.enumerated() {
            let morph = MedicalMorphologyAnalyzer.analyze(item.0)?.formattedSummary ?? ""
            let card = Flashcard(
                term: item.0,
                definition: item.1,
                notes: item.2,
                sortOrder: offset + 2,
                phoneticOrMorphology: morph,
                studySet: studySet
            )
            context.insert(card)
            studySet.cards.append(card)
        }
    }

    private static func insertAcademicCards(into studySet: StudySet, context: ModelContext) {
        let items: [(String, String, String, String)] = [
            ("mitigate", "減輕、緩和（風險或傷害）", "[v. 動詞] 論文摘要高頻字", "Early vaccination helps mitigate the severity of seasonal outbreaks."),
            ("corroborate", "證實、佐證（研究結果）", "[v. 動詞] 實證研究常用", "Longitudinal trials corroborate our initial laboratory observations."),
            ("prevalent", "普遍存在的、盛行的", "[adj. 形容詞] 流行病學高頻", "Iron deficiency remains prevalent among adolescent athletes."),
            ("ambiguity", "模稜兩可、歧義", "[n. 名詞] 條文與論述分析", "Clear diagnostic criteria reduce ambiguity across clinical centers."),
            ("exacerbate", "使惡化、加劇", "[v. 動詞] 症狀加重常用", "Air pollution can exacerbate chronic respiratory conditions."),
            ("coherent", "連貫的、合乎邏輯的", "[adj. 形容詞] 寫作與簡報評估", "The authors present a coherent framework for interpreting the data."),
            ("empirical", "實證的、基於觀察實驗的", "[adj. 形容詞] 科學方法核心字", "Every clinical guideline should rest on solid empirical evidence."),
            ("paradigm", "典範、思維模式", "[n. 名詞] 學術轉折常用", "Targeted therapies triggered a paradigm shift in modern oncology."),
            ("unprecedented", "史無前例的、空前的", "[adj. 形容詞] 趨勢報告高頻", "Genomic sequencing achieved unprecedented speed over the past decade."),
            ("susceptible", "易受影響的、易感染的", "[adj. 形容詞] 常接介系詞 to", "Elderly patients are more susceptible to secondary bacterial infections."),
            ("synthesis", "綜合、合成", "[n. 名詞] 文獻綜述與生化", "Protein synthesis accelerates rapidly during tissue repair."),
            ("disseminate", "散播、傳播（知識或成果）", "[v. 動詞] 學術發表常用", "Open-access journals help disseminate medical findings worldwide.")
        ]

        for (idx, item) in items.enumerated() {
            let card = Flashcard(
                term: item.0,
                definition: item.1,
                notes: item.3,
                sortOrder: idx,
                phoneticOrMorphology: item.2,
                studySet: studySet
            )
            context.insert(card)
            studySet.cards.append(card)
        }
    }

    private static func renderHeartChambersDiagram() -> UIImage {
        let size = CGSize(width: 800, height: 520)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            let heartOutline = UIBezierPath(roundedRect: CGRect(x: 80, y: 70, width: 640, height: 390), cornerRadius: 90)
            UIColor(hex: "#F5E1E9").setFill()
            UIColor(hex: "#C85278").setStroke()
            heartOutline.lineWidth = 6
            heartOutline.fill()
            heartOutline.stroke()

            // Septum divider
            let septum = UIBezierPath()
            septum.move(to: CGPoint(x: 400, y: 80))
            septum.addLine(to: CGPoint(x: 400, y: 450))
            septum.move(to: CGPoint(x: 90, y: 255))
            septum.addLine(to: CGPoint(x: 710, y: 255))
            UIColor(hex: "#8B5897").withAlphaComponent(0.55).setStroke()
            septum.lineWidth = 4
            septum.stroke()

            let drawLabel: (String, CGRect, UIColor) -> Void = { text, rect, color in
                let box = UIBezierPath(roundedRect: rect, cornerRadius: 16)
                color.withAlphaComponent(0.16).setFill()
                color.setStroke()
                box.lineWidth = 2.5
                box.fill()
                box.stroke()

                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 22),
                    .foregroundColor: UIColor(hex: "#2E1B24")
                ]
                let ns = NSString(string: text)
                let s = ns.size(withAttributes: attrs)
                ns.draw(at: CGPoint(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2), withAttributes: attrs)
            }

            drawLabel("Right Atrium\n右心房", CGRect(x: 112, y: 114, width: 240, height: 94), UIColor(hex: "#6F5B8C"))
            drawLabel("Left Atrium\n左心房", CGRect(x: 448, y: 114, width: 240, height: 94), UIColor(hex: "#C85278"))
            drawLabel("Right Ventricle\n右心室", CGRect(x: 112, y: 291, width: 240, height: 104), UIColor(hex: "#6F5B8C"))
            drawLabel("Left Ventricle\n左心室", CGRect(x: 448, y: 291, width: 240, height: 104), UIColor(hex: "#A63D63"))
        }
    }

    private static func renderNeuronDiagram() -> UIImage {
        let size = CGSize(width: 800, height: 480)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(hex: "#FDF1F5").setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Soma + Axon backbone
            let soma = UIBezierPath(ovalIn: CGRect(x: 105, y: 165, width: 140, height: 140))
            UIColor(hex: "#8B5897").withAlphaComponent(0.28).setFill()
            UIColor(hex: "#8B5897").setStroke()
            soma.lineWidth = 5
            soma.fill()
            soma.stroke()

            let axon = UIBezierPath()
            axon.move(to: CGPoint(x: 245, y: 235))
            axon.addLine(to: CGPoint(x: 615, y: 235))
            UIColor(hex: "#C85278").setStroke()
            axon.lineWidth = 8
            axon.stroke()

            // Myelin segments
            for x in [285, 365, 445] {
                let sheath = UIBezierPath(roundedRect: CGRect(x: x, y: 205, width: 62, height: 60), cornerRadius: 18)
                UIColor(hex: "#C97A53").withAlphaComponent(0.32).setFill()
                UIColor(hex: "#C97A53").setStroke()
                sheath.lineWidth = 3
                sheath.fill()
                sheath.stroke()
            }

            let drawBadge: (String, CGRect) -> Void = { text, rect in
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 22),
                    .foregroundColor: UIColor(hex: "#2E1B24")
                ]
                let ns = NSString(string: text)
                let s = ns.size(withAttributes: attrs)
                ns.draw(at: CGPoint(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2), withAttributes: attrs)
            }

            drawBadge("Dendrites 樹突", CGRect(x: 80, y: 115, width: 208, height: 96))
            drawBadge("Myelin 髓鞘", CGRect(x: 288, y: 260, width: 224, height: 76))
            drawBadge("Terminal 末梢", CGRect(x: 544, y: 134, width: 192, height: 105))
        }
    }
}
