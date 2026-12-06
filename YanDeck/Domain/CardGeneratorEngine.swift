import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

struct GeneratedCardDraft: Identifiable, Hashable {
    let id: UUID
    var term: String
    var definition: String
    var notes: String
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        term: String,
        definition: String,
        notes: String = "",
        isSelected: Bool = true
    ) {
        self.id = id
        self.term = term
        self.definition = definition
        self.notes = notes
        self.isSelected = isSelected
    }
}

enum CardGeneratorEngineKind: String, CaseIterable, Identifiable {
    case appleOnDevice = "appleOnDevice"
    case freeLocalNLP = "freeLocalNLP"
    case optionalBYOK = "optionalBYOK"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appleOnDevice: return "Apple 裝置端 AI（免費離線）"
        case .freeLocalNLP: return "智慧筆記切卡與詞性引擎（免費離線）"
        case .optionalBYOK: return "自訂外部 API（選配 BYOK）"
        }
    }
}

protocol CardGeneratorProtocol {
    func generateCards(from inputText: String, maxCount: Int) async throws -> [GeneratedCardDraft]
}

enum CardGeneratorFactory {
    static var isAppleFoundationModelAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    static func generateBestFree(from text: String, maxCount: Int = 12) async -> (engine: CardGeneratorEngineKind, cards: [GeneratedCardDraft]) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), SystemLanguageModel.default.isAvailable {
            let fm = FoundationModelsCardGenerator()
            if let cards = try? await fm.generateCards(from: text, maxCount: maxCount), !cards.isEmpty {
                return (.appleOnDevice, cards)
            }
        }
        #endif

        let nlp = NLPCardGenerator()
        let cards = (try? await nlp.generateCards(from: text, maxCount: maxCount)) ?? []
        return (.freeLocalNLP, cards)
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
struct FoundationModelsCardGenerator: CardGeneratorProtocol {
    func generateCards(from inputText: String, maxCount: Int) async throws -> [GeneratedCardDraft] {
        guard SystemLanguageModel.default.isAvailable else {
            return try await NLPCardGenerator().generateCards(from: inputText, maxCount: maxCount)
        }

        let session = LanguageModelSession(
            model: SystemLanguageModel.default,
            instructions: """
            You are a flashcard study assistant. Extract up to \(maxCount) clear study flashcards from the user's text.
            Output strictly one card per line using the exact format:
            TERM ||| DEFINITION ||| EXAMPLE_OR_NOTE
            Do not output markdown bullets or numbering.
            """
        )

        let response = try await session.respond(to: inputText)
        let parsed = response.content
            .components(separatedBy: .newlines)
            .compactMap { line -> GeneratedCardDraft? in
                let parts = line.components(separatedBy: "|||").map {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
                let note = parts.count >= 3 ? parts[2] : ""
                return GeneratedCardDraft(term: parts[0], definition: parts[1], notes: note)
            }

        if !parsed.isEmpty {
            return Array(parsed.prefix(maxCount))
        }
        return try await NLPCardGenerator().generateCards(from: inputText, maxCount: maxCount)
    }
}
#endif

/// Universal 100% free offline NLP card extractor using Apple NaturalLanguage framework.
struct NLPCardGenerator: CardGeneratorProtocol {
    func generateCards(from inputText: String, maxCount: Int = 12) async throws -> [GeneratedCardDraft] {
        extractCards(from: inputText, maxCount: maxCount)
    }

    func extractCards(from inputText: String, maxCount: Int = 12) -> [GeneratedCardDraft] {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 1. Try structured delimiter parsing first (Term: Def, Term - Def, Term — Def, Term \t Def)
        let structured = parseStructuredLines(trimmed, maxCount: maxCount)
        if !structured.isEmpty {
            return structured
        }

        // 2. Fallback to NaturalLanguage prose keyword & context-sentence extraction
        return extractFromProse(trimmed, maxCount: maxCount)
    }

    func suggestExampleNote(term: String, definition: String) -> String {
        let trimmedTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDef = definition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTerm.isEmpty else { return "" }

        let tagger = NLTagger(tagSchemes: [.lexicalClass, .language])
        tagger.string = trimmedTerm
        var detectedPOS = ""
        tagger.enumerateTags(
            in: trimmedTerm.startIndex..<trimmedTerm.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: [.omitPunctuation, .omitWhitespace]
        ) { tag, _ in
            if let tag, detectedPOS.isEmpty {
                detectedPOS = localizedLexicalClass(tag)
            }
            return false
        }

        let posBadge = detectedPOS.isEmpty ? "詞彙" : detectedPOS
        if trimmedDef.isEmpty {
            return "[\(posBadge)] 例句：Please review \"\(trimmedTerm)\" in context."
        }
        return "[\(posBadge)] 記憶提示：\(trimmedTerm) — \(trimmedDef)"
    }

    private func parseStructuredLines(_ text: String, maxCount: Int) -> [GeneratedCardDraft] {
        let separators = ["\t", " - ", " — ", " – ", "：", ": ", " -> ", " => "]
        var results: [GeneratedCardDraft] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = cleanBulletPrefix(rawLine.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !line.isEmpty else { continue }

            for sep in separators {
                if let range = line.range(of: sep) {
                    let left = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let right = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !left.isEmpty && !right.isEmpty {
                        results.append(GeneratedCardDraft(term: left, definition: right, notes: suggestExampleNote(term: left, definition: right)))
                        break
                    }
                }
            }
            if results.count >= maxCount { break }
        }
        return results
    }

    private func extractFromProse(_ text: String, maxCount: Int) -> [GeneratedCardDraft] {
        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        sentenceTokenizer.string = text
        var sentences: [String] = []
        sentenceTokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { sentences.append(s) }
            return true
        }

        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        var seenTerms: Set<String> = []
        var drafts: [GeneratedCardDraft] = []

        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: [.omitPunctuation, .omitWhitespace, .omitOther]
        ) { tag, tokenRange in
            guard let tag, tag == .noun || tag == .verb || tag == .adjective else { return true }
            let word = String(text[tokenRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let key = word.lowercased()
            guard word.count >= 3, !seenTerms.contains(key) else { return true }

            if let matchingSentence = sentences.first(where: { $0.localizedCaseInsensitiveContains(word) }) {
                seenTerms.insert(key)
                let pos = localizedLexicalClass(tag)
                drafts.append(
                    GeneratedCardDraft(
                        term: word,
                        definition: "[\(pos)] \(matchingSentence)",
                        notes: "由筆記段落自動擷取重點詞彙"
                    )
                )
            }
            return drafts.count < maxCount
        }

        if drafts.isEmpty {
            for sentence in sentences.prefix(maxCount) {
                drafts.append(GeneratedCardDraft(term: sentence, definition: "請補充重點解釋", notes: ""))
            }
        }
        return drafts
    }

    private func cleanBulletPrefix(_ line: String) -> String {
        var result = line
        for prefix in ["- ", "• ", "* ", "· "] {
            if result.hasPrefix(prefix) {
                result.removeFirst(prefix.count)
                return result.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        if let dotRange = result.range(of: #"^\d+[\.\)]\s*"#, options: .regularExpression) {
            result.removeSubrange(dotRange)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func localizedLexicalClass(_ tag: NLTag) -> String {
        switch tag {
        case .noun: return "名詞"
        case .verb: return "動詞"
        case .adjective: return "形容詞"
        case .adverb: return "副詞"
        default: return "詞彙"
        }
    }
}

enum OptionalEndpointError: LocalizedError {
    case notConfigured
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "尚未在「統計與設定」填入自訂 API 位址與金鑰"
        case .invalidResponse:
            return "外部 API 回應格式無法解析"
        }
    }
}

/// Optional user-supplied OpenAI-compatible or local Ollama endpoint (disabled by default; $0 optional BYOK).
struct OptionalEndpointCardGenerator: CardGeneratorProtocol {
    static let endpointKey = "yandeck.byok.endpointURL"
    static let apiKeyStorageKey = "yandeck.byok.apiKey"
    static let modelStorageKey = "yandeck.byok.modelName"

    func generateCards(from inputText: String, maxCount: Int) async throws -> [GeneratedCardDraft] {
        let endpointString = UserDefaults.standard.string(forKey: Self.endpointKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let url = URL(string: endpointString), !endpointString.isEmpty else {
            throw OptionalEndpointError.notConfigured
        }

        let apiKey = UserDefaults.standard.string(forKey: Self.apiKeyStorageKey) ?? ""
        let model = UserDefaults.standard.string(forKey: Self.modelStorageKey) ?? "gpt-4o-mini"

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": model,
            "messages": [
                [
                    "role": "system",
                    "content": "Extract up to \(maxCount) flashcards. Output one per line: TERM ||| DEFINITION ||| NOTE"
                ],
                [
                    "role": "user",
                    "content": inputText
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw OptionalEndpointError.invalidResponse
        }

        let drafts = content.components(separatedBy: .newlines).compactMap { line -> GeneratedCardDraft? in
            let parts = line.components(separatedBy: "|||").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
            return GeneratedCardDraft(term: parts[0], definition: parts[1], notes: parts.count >= 3 ? parts[2] : "")
        }
        return Array(drafts.prefix(maxCount))
    }
}
