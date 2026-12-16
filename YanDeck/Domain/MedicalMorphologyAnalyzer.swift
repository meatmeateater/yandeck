import Foundation

struct MorphologyPart: Equatable, Identifiable {
    enum PartKind: String {
        case prefix = "字首"
        case root = "字根"
        case suffix = "字尾"
    }

    let kind: PartKind
    let morpheme: String
    let meaning: String

    var id: String { "\(kind.rawValue)-\(morpheme)" }
}

struct MorphologyBreakdown: Equatable {
    let parts: [MorphologyPart]

    var formattedSummary: String {
        parts.map { part in
            switch part.kind {
            case .prefix: return "\(part.morpheme)-（\(part.meaning)）"
            case .root: return "\(part.morpheme)（\(part.meaning)）"
            case .suffix: return "-\(part.morpheme)（\(part.meaning)）"
            }
        }
        .joined(separator: " + ")
    }
}

/// Offline Greek/Latin medical morphology analyzer (100% free, zero network required).
enum MedicalMorphologyAnalyzer {
    private struct MorphemeEntry {
        let key: String
        let meaning: String
    }

    private static let prefixes: [MorphemeEntry] = [
        .init(key: "trans", meaning: "跨越/穿透"),
        .init(key: "hyper", meaning: "過高/過度"),
        .init(key: "inter", meaning: "之間"),
        .init(key: "intra", meaning: "內部"),
        .init(key: "micro", meaning: "微小"),
        .init(key: "macro", meaning: "巨大"),
        .init(key: "brady", meaning: "緩慢"),
        .init(key: "tachy", meaning: "快速"),
        .init(key: "oligo", meaning: "稀少/過少"),
        .init(key: "retro", meaning: "向後/背後"),
        .init(key: "super", meaning: "上方/超越"),
        .init(key: "supra", meaning: "上方"),
        .init(key: "infra", meaning: "下方"),
        .init(key: "hypo", meaning: "過低/不足"),
        .init(key: "peri", meaning: "周圍"),
        .init(key: "endo", meaning: "內部/內膜"),
        .init(key: "ecto", meaning: "外部"),
        .init(key: "para", meaning: "旁/異常"),
        .init(key: "poly", meaning: "多/頻繁"),
        .init(key: "hemi", meaning: "半側"),
        .init(key: "semi", meaning: "一半"),
        .init(key: "anti", meaning: "抗/對抗"),
        .init(key: "auto", meaning: "自體"),
        .init(key: "post", meaning: "之後"),
        .init(key: "ante", meaning: "之前"),
        .init(key: "sub", meaning: "下/次"),
        .init(key: "pre", meaning: "前/預先"),
        .init(key: "pro", meaning: "前/促進"),
        .init(key: "epi", meaning: "表層/之上"),
        .init(key: "dys", meaning: "困難/異常"),
        .init(key: "mal", meaning: "不良/異常"),
        .init(key: "neo", meaning: "新生"),
        .init(key: "pan", meaning: "全部/廣泛"),
        .init(key: "bi", meaning: "雙/兩"),
        .init(key: "tri", meaning: "三"),
        .init(key: "an", meaning: "無/缺乏"),
        .init(key: "a", meaning: "無/缺乏")
    ]

    private static let suffixes: [MorphemeEntry] = [
        .init(key: "sclerosis", meaning: "硬化"),
        .init(key: "stenosis", meaning: "狹窄"),
        .init(key: "malacia", meaning: "軟化"),
        .init(key: "rrhagia", meaning: "大出血"),
        .init(key: "rrhage", meaning: "出血"),
        .init(key: "ectomy", meaning: "切除術"),
        .init(key: "ostomy", meaning: "造口術"),
        .init(key: "oscopy", meaning: "內視鏡檢查"),
        .init(key: "megaly", meaning: "腫大"),
        .init(key: "graphy", meaning: "造影/攝影檢查"),
        .init(key: "trophy", meaning: "營養/發育"),
        .init(key: "plasty", meaning: "整形/修補術"),
        .init(key: "stasis", meaning: "停滯/止血"),
        .init(key: "phobia", meaning: "恐懼症"),
        .init(key: "logist", meaning: "專科醫師/學者"),
        .init(key: "otomy", meaning: "切開術"),
        .init(key: "pathy", meaning: "病變"),
        .init(key: "rrhea", meaning: "流出/過多"),
        .init(key: "penia", meaning: "缺乏/減少"),
        .init(key: "lysis", meaning: "溶解/分解"),
        .init(key: "algia", meaning: "疼痛"),
        .init(key: "edema", meaning: "水腫"),
        .init(key: "genic", meaning: "引起的"),
        .init(key: "gram", meaning: "記錄圖"),
        .init(key: "itis", meaning: "發炎"),
        .init(key: "emia", meaning: "血液狀態"),
        .init(key: "osis", meaning: "異常/病症"),
        .init(key: "cyte", meaning: "細胞"),
        .init(key: "tomy", meaning: "切開"),
        .init(key: "logy", meaning: "學科"),
        .init(key: "pnea", meaning: "呼吸"),
        .init(key: "uria", meaning: "尿液狀態"),
        .init(key: "oma", meaning: "腫瘤"),
        .init(key: "ia", meaning: "狀態/病症")
    ]

    private static let roots: [MorphemeEntry] = [
        .init(key: "cholecyst", meaning: "膽囊"),
        .init(key: "encephal", meaning: "腦"),
        .init(key: "ophthalm", meaning: "眼睛"),
        .init(key: "bronch", meaning: "支氣管"),
        .init(key: "pulmon", meaning: "肺"),
        .init(key: "cerebr", meaning: "大腦"),
        .init(key: "thromb", meaning: "血栓/凝塊"),
        .init(key: "vascul", meaning: "血管"),
        .init(key: "thyroid", meaning: "甲狀腺"),
        .init(key: "laryng", meaning: "喉"),
        .init(key: "carcin", meaning: "癌/惡性"),
        .init(key: "dermat", meaning: "皮膚"),
        .init(key: "hemat", meaning: "血液"),
        .init(key: "erythr", meaning: "紅/紅血球"),
        .init(key: "gastr", meaning: "胃"),
        .init(key: "enter", meaning: "腸"),
        .init(key: "hepat", meaning: "肝臟"),
        .init(key: "nephr", meaning: "腎臟"),
        .init(key: "pneum", meaning: "肺/呼吸"),
        .init(key: "cardi", meaning: "心臟"),
        .init(key: "card", meaning: "心臟"),
        .init(key: "arthr", meaning: "關節"),
        .init(key: "oste", meaning: "骨骼"),
        .init(key: "splen", meaning: "脾臟"),
        .init(key: "psych", meaning: "心理/精神"),
        .init(key: "leuk", meaning: "白/白血球"),
        .init(key: "glyc", meaning: "糖/血糖"),
        .init(key: "neur", meaning: "神經"),
        .init(key: "angi", meaning: "血管"),
        .init(key: "derm", meaning: "皮膚"),
        .init(key: "rhin", meaning: "鼻"),
        .init(key: "path", meaning: "疾病"),
        .init(key: "hist", meaning: "組織"),
        .init(key: "hem", meaning: "血液"),
        .init(key: "cyt", meaning: "細胞"),
        .init(key: "lip", meaning: "脂肪"),
        .init(key: "my", meaning: "肌肉"),
        .init(key: "ot", meaning: "耳"),
        .init(key: "ur", meaning: "尿/泌尿"),
        .init(key: "ren", meaning: "腎臟")
    ]

    static func analyze(_ rawWord: String) -> MorphologyBreakdown? {
        let word = rawWord
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter(\.isLetter)

        guard word.count >= 5 else { return nil }

        var remaining = word
        var foundPrefix: MorphologyPart?
        var foundSuffix: MorphologyPart?

        // 1. Match suffix first (usually the clearest anchor in medical terminology)
        for s in suffixes where remaining.hasSuffix(s.key) && remaining.count - s.key.count >= 2 {
            foundSuffix = MorphologyPart(kind: .suffix, morpheme: s.key, meaning: s.meaning)
            remaining.removeLast(s.key.count)
            if remaining.hasSuffix("o") && remaining.count >= 3 {
                // Keep connecting vowel tolerance handled during root matching
            }
            break
        }

        // 2. Match prefix (avoid stealing the entire root)
        for p in prefixes where remaining.hasPrefix(p.key) && remaining.count - p.key.count >= 2 {
            // Guard single-letter "a-" unless remaining clearly matches a known root
            if p.key == "a" {
                let tail = String(remaining.dropFirst(1))
                if !roots.contains(where: { tail.hasPrefix($0.key) }) { continue }
            }
            foundPrefix = MorphologyPart(kind: .prefix, morpheme: p.key, meaning: p.meaning)
            remaining.removeFirst(p.key.count)
            break
        }

        // 3. Extract 1 or 2 medical roots from the remaining stem
        let foundRoots = extractRoots(from: remaining)

        var parts: [MorphologyPart] = []
        if let foundPrefix { parts.append(foundPrefix) }
        parts.append(contentsOf: foundRoots)
        if let foundSuffix { parts.append(foundSuffix) }

        // Require at least 2 recognized medical morphemes, with at least one root or suffix
        guard parts.count >= 2 else { return nil }
        let hasMedicalCore = !foundRoots.isEmpty || (foundPrefix != nil && foundSuffix != nil)
        guard hasMedicalCore else { return nil }

        return MorphologyBreakdown(parts: parts)
    }

    private static func extractRoots(from stem: String) -> [MorphologyPart] {
        var cursor = stem
        var matched: [MorphologyPart] = []
        var iterations = 0

        while !cursor.isEmpty && iterations < 3 {
            iterations += 1
            if let root = roots.first(where: { cursor.hasPrefix($0.key) }) {
                matched.append(MorphologyPart(kind: .root, morpheme: root.key, meaning: root.meaning))
                cursor.removeFirst(root.key.count)
                if cursor.hasPrefix("o") || cursor.hasPrefix("i") {
                    cursor.removeFirst()
                }
            } else {
                // Skip single linking vowel if encountered
                if (cursor.hasPrefix("o") || cursor.hasPrefix("i")) && cursor.count > 1 {
                    cursor.removeFirst()
                } else {
                    break
                }
            }
        }
        return matched
    }
}
