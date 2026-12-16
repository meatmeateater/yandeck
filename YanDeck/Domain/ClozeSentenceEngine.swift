import Foundation
import NaturalLanguage

struct ClozePrompt: Equatable {
    let maskedSentence: String
    let answerInSentence: String
    let baseTerm: String
    let posHint: String
}

struct TextbookWordCandidate: Identifiable, Hashable {
    let id: UUID
    let word: String
    let sourceSentence: String
    let posHint: String
    let morphologyHint: String?

    var isMedicalLikely: Bool {
        morphologyHint != nil
    }
}

enum ClozeSentenceEngine {
    static func makeCloze(term: String, sentence: String) -> ClozePrompt? {
        let cleanTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSentence = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTerm.isEmpty, cleanSentence.count > cleanTerm.count + 4 else { return nil }

        // 1. Direct case-insensitive exact phrase/word boundary match first
        if let directRange = findWordMatchRange(for: cleanTerm, in: cleanSentence) {
            let matchedWord = String(cleanSentence[directRange])
            let masked = cleanSentence.replacingCharacters(in: directRange, with: "______")
            let pos = detectPOS(for: matchedWord, in: cleanSentence)
            return ClozePrompt(
                maskedSentence: masked,
                answerInSentence: matchedWord,
                baseTerm: cleanTerm,
                posHint: pos
            )
        }

        // 2. Lemma-aware & deterministic English inflection match
        let targetLemma = lemma(of: cleanTerm)
        guard !cleanTerm.contains(" ") else { return nil }

        let stems = inflectionStems(for: cleanTerm, lemma: targetLemma)
        let tagger = NLTagger(tagSchemes: [.lemma, .lexicalClass])
        tagger.string = cleanSentence
        tagger.setLanguage(.english, range: cleanSentence.startIndex..<cleanSentence.endIndex)
        var matchedRange: Range<String.Index>?
        var matchedPOS = ""

        tagger.enumerateTags(
            in: cleanSentence.startIndex..<cleanSentence.endIndex,
            unit: .word,
            scheme: .lemma,
            options: [.omitPunctuation, .omitWhitespace]
        ) { tag, tokenRange in
            let token = String(cleanSentence[tokenRange])
            let lowerToken = token.lowercased()
            let tokenLemma = (tag?.rawValue ?? lowerToken).lowercased()
            let matchesLemma = !targetLemma.isEmpty && tokenLemma == targetLemma
            let matchesStem = stems.contains { stem in
                lowerToken == stem || (lowerToken.hasPrefix(stem) && lowerToken.count <= stem.count + 4)
            }
            if matchesLemma || matchesStem {
                matchedRange = tokenRange
                let posTag = tagger.tag(at: tokenRange.lowerBound, unit: .word, scheme: .lexicalClass).0
                matchedPOS = localizedPOS(posTag)
                return false
            }
            return true
        }

        if let matchedRange {
            let matchedWord = String(cleanSentence[matchedRange])
            let masked = cleanSentence.replacingCharacters(in: matchedRange, with: "______")
            return ClozePrompt(
                maskedSentence: masked,
                answerInSentence: matchedWord,
                baseTerm: cleanTerm,
                posHint: matchedPOS.isEmpty ? detectPOS(for: cleanTerm, in: cleanTerm) : matchedPOS
            )
        }

        return nil
    }

    static func extractWords(from lines: [String], maxWords: Int = 40) -> [TextbookWordCandidate] {
        let joined = lines.joined(separator: " ")
        guard !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        sentenceTokenizer.string = joined
        var sentences: [String] = []
        sentenceTokenizer.enumerateTokens(in: joined.startIndex..<joined.endIndex) { range, _ in
            let s = String(joined[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { sentences.append(s) }
            return true
        }
        if sentences.isEmpty {
            sentences = lines
        }

        let stopWords: Set<String> = [
            "the", "and", "that", "this", "with", "from", "have", "were", "been",
            "they", "their", "there", "which", "would", "could", "should", "about",
            "into", "after", "before", "while", "where", "when", "what", "will",
            "than", "then", "also", "some", "more", "most", "very", "such"
        ]

        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = joined
        tagger.setLanguage(.english, range: joined.startIndex..<joined.endIndex)

        var seen: Set<String> = []
        var candidates: [TextbookWordCandidate] = []

        tagger.enumerateTags(
            in: joined.startIndex..<joined.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: [.omitPunctuation, .omitWhitespace, .omitOther]
        ) { tag, range in
            let token = String(joined[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = token.lowercased()
            guard token.count >= 4,
                  token.allSatisfy(\.isLetter),
                  !stopWords.contains(lower),
                  !seen.contains(lower) else {
                return true
            }

            let morphology = MedicalMorphologyAnalyzer.analyze(token)?.formattedSummary
            // Prefer content words (or any Latinate/Greek medical word even if NLTagger labels it .otherWord)
            if morphology == nil, let tag, ![NLTag.noun, .verb, .adjective, .adverb].contains(tag) {
                return true
            }

            seen.insert(lower)
            let contextSentence = sentences.first(where: { $0.localizedCaseInsensitiveContains(token) }) ?? joined
            candidates.append(
                TextbookWordCandidate(
                    id: UUID(),
                    word: token,
                    sourceSentence: contextSentence,
                    posHint: localizedPOS(tag),
                    morphologyHint: morphology
                )
            )
            return candidates.count < maxWords
        }

        return candidates
    }

    private static func findWordMatchRange(for term: String, in text: String) -> Range<String.Index>? {
        let escaped = NSRegularExpression.escapedPattern(for: term)
        let pattern = "\\b\(escaped)\\b"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive])
    }

    private static func inflectionStems(for word: String, lemma: String) -> [String] {
        var stems: [String] = []
        let base = word.lowercased()
        if !lemma.isEmpty { stems.append(lemma) }
        stems.append(base)
        if base.hasSuffix("y"), base.count > 3 {
            stems.append(String(base.dropLast()) + "i")
        } else if base.hasSuffix("e"), base.count > 3 {
            stems.append(String(base.dropLast()))
        }
        return stems
    }

    private static func lemma(of word: String) -> String {
        let lower = word.lowercased()
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = lower
        tagger.setLanguage(.english, range: lower.startIndex..<lower.endIndex)
        let tag = tagger.tag(at: lower.startIndex, unit: .word, scheme: .lemma).0
        return (tag?.rawValue ?? lower).lowercased()
    }

    private static func detectPOS(for word: String, in sentence: String) -> String {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = sentence
        tagger.setLanguage(.english, range: sentence.startIndex..<sentence.endIndex)
        if let range = sentence.range(of: word, options: .caseInsensitive) {
            let tag = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lexicalClass).0
            return localizedPOS(tag)
        }
        return ""
    }

    private static func localizedPOS(_ tag: NLTag?) -> String {
        switch tag {
        case .noun: return "n. 名詞"
        case .verb: return "v. 動詞"
        case .adjective: return "adj. 形容詞"
        case .adverb: return "adv. 副詞"
        default: return ""
        }
    }
}
