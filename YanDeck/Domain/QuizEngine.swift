import Foundation

struct CardSnapshot: Identifiable, Hashable {
    let id: UUID
    let term: String
    let definition: String
    let notes: String
    let frontImageFile: String?
    let backImageFile: String?

    init(
        id: UUID = UUID(),
        term: String,
        definition: String,
        notes: String = "",
        frontImageFile: String? = nil,
        backImageFile: String? = nil
    ) {
        self.id = id
        self.term = term
        self.definition = definition
        self.notes = notes
        self.frontImageFile = frontImageFile
        self.backImageFile = backImageFile
    }

    init(card: Flashcard) {
        self.id = card.id
        self.term = card.term
        self.definition = card.definition
        self.notes = card.notes
        self.frontImageFile = card.frontImageFile
        self.backImageFile = card.backImageFile
    }

    var trimmedTerm: String {
        term.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedDefinition: String {
        definition.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasFrontContent: Bool {
        !trimmedTerm.isEmpty || frontImageFile != nil
    }

    var hasBackContent: Bool {
        !trimmedDefinition.isEmpty || backImageFile != nil
    }
}

enum QuizDirection: String, CaseIterable, Identifiable {
    case frontToBack = "frontToBack"
    case backToFront = "backToFront"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .frontToBack: return "看正面選背面"
        case .backToFront: return "看背面選正面"
        }
    }
}

struct MultipleChoiceOption: Identifiable, Hashable {
    let id: UUID
    let text: String
    let imageFile: String?
}

struct MultipleChoiceQuestion: Identifiable, Hashable {
    let id: UUID
    let cardID: UUID
    let promptText: String
    let promptImageFile: String?
    let options: [MultipleChoiceOption]
    let correctOptionID: UUID
}

enum MatchSide: String, Hashable {
    case front
    case back
}

struct MatchTile: Identifiable, Hashable {
    let id: UUID
    let pairID: UUID
    let text: String
    let imageFile: String?
    let side: MatchSide
}

enum TestQuestionKind: String, CaseIterable {
    case trueFalse
    case multipleChoice
    case written
}

struct TestExamQuestion: Identifiable, Hashable {
    let id: UUID
    let cardID: UUID
    let kind: TestQuestionKind
    let promptText: String
    let promptImageFile: String?
    let proposedAnswerText: String?
    let proposedAnswerImageFile: String?
    let expectedBoolAnswer: Bool?
    let options: [MultipleChoiceOption]
    let correctOptionID: UUID?
    let expectedWrittenAnswer: String?
}

enum TestUserAnswer: Hashable {
    case trueFalse(Bool)
    case multipleChoice(UUID)
    case written(String)
}

struct TestGradedItem: Identifiable {
    let id: UUID
    let question: TestExamQuestion
    let isCorrect: Bool
    let userSummary: String
    let correctSummary: String
}

struct TestExamResult {
    let items: [TestGradedItem]
    let correctCount: Int
    let totalCount: Int

    var scorePercentage: Int {
        guard totalCount > 0 else { return 0 }
        return Int(round(Double(correctCount) / Double(totalCount) * 100))
    }

    var wrongCardIDs: [UUID] {
        items.filter { !$0.isCorrect }.map(\.question.cardID)
    }
}

enum QuizEngine {
    static func filterWritableCards(_ cards: [CardSnapshot]) -> [CardSnapshot] {
        cards.filter { !$0.trimmedTerm.isEmpty && $0.hasBackContent }
    }

    static func generateMultipleChoice(
        cards: [CardSnapshot],
        direction: QuizDirection = .frontToBack
    ) -> [MultipleChoiceQuestion] {
        let valid = cards.filter { $0.hasFrontContent && $0.hasBackContent }
        guard valid.count >= 2 else { return [] }
        return generateMultipleChoice(
            targets: valid.shuffled(),
            distractorPool: valid,
            direction: direction
        )
    }

    static func generateMultipleChoice(
        targets: [CardSnapshot],
        distractorPool: [CardSnapshot],
        direction: QuizDirection = .frontToBack
    ) -> [MultipleChoiceQuestion] {
        let validTargets = targets.filter { $0.hasFrontContent && $0.hasBackContent }
        let validPool = distractorPool.filter { $0.hasFrontContent && $0.hasBackContent }
        guard !validTargets.isEmpty, validPool.count >= 2 else { return [] }

        let optionCount = min(4, validPool.count)
        let poolCount = validPool.count

        return validTargets.map { target in
            var usedIDs: Set<UUID> = [target.id]
            var distractors: [CardSnapshot] = []
            distractors.reserveCapacity(optionCount - 1)

            // Fast random index sampling: O(optionCount) instead of O(poolCount) shuffle per target
            var attempts = 0
            while distractors.count < optionCount - 1 && attempts < 24 {
                attempts += 1
                let idx = Int.random(in: 0..<poolCount)
                let candidate = validPool[idx]
                if usedIDs.insert(candidate.id).inserted {
                    distractors.append(candidate)
                }
            }

            if distractors.count < optionCount - 1 {
                for candidate in validPool where distractors.count < optionCount - 1 {
                    if usedIDs.insert(candidate.id).inserted {
                        distractors.append(candidate)
                    }
                }
            }

            let pool = ([target] + distractors).shuffled()
            let options = pool.map { item in
                MultipleChoiceOption(
                    id: item.id,
                    text: direction == .frontToBack ? item.trimmedDefinition : item.trimmedTerm,
                    imageFile: direction == .frontToBack ? item.backImageFile : item.frontImageFile
                )
            }

            return MultipleChoiceQuestion(
                id: UUID(),
                cardID: target.id,
                promptText: direction == .frontToBack ? target.trimmedTerm : target.trimmedDefinition,
                promptImageFile: direction == .frontToBack ? target.frontImageFile : target.backImageFile,
                options: options,
                correctOptionID: target.id
            )
        }
    }

    static func evaluateWrittenAnswer(
        userAnswer: String,
        expectedTerm: String,
        strictPunctuation: Bool = false
    ) -> Bool {
        let normalizedUser = normalizeAnswer(userAnswer, strictPunctuation: strictPunctuation)
        let normalizedExpected = normalizeAnswer(expectedTerm, strictPunctuation: strictPunctuation)
        guard !normalizedExpected.isEmpty else { return false }
        return normalizedUser == normalizedExpected
    }

    static func normalizeAnswer(_ text: String, strictPunctuation: Bool = false) -> String {
        let folded = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)

        let collapsedSpaces = folded
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        if strictPunctuation {
            return collapsedSpaces
        }

        let strippedScalars = collapsedSpaces.unicodeScalars.filter { scalar in
            !CharacterSet.punctuationCharacters.contains(scalar)
        }
        return String(String.UnicodeScalarView(strippedScalars))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func generateMatchTiles(
        cards: [CardSnapshot],
        maxPairs: Int = 6
    ) -> [MatchTile] {
        let valid = cards.filter { $0.hasFrontContent && $0.hasBackContent }
        guard valid.count >= 2, maxPairs >= 2 else { return [] }

        let chosen = Array(valid.shuffled().prefix(min(maxPairs, valid.count)))
        var tiles: [MatchTile] = []
        for card in chosen {
            tiles.append(
                MatchTile(
                    id: UUID(),
                    pairID: card.id,
                    text: card.trimmedTerm,
                    imageFile: card.frontImageFile,
                    side: .front
                )
            )
            tiles.append(
                MatchTile(
                    id: UUID(),
                    pairID: card.id,
                    text: card.trimmedDefinition,
                    imageFile: card.backImageFile,
                    side: .back
                )
            )
        }
        return tiles.shuffled()
    }

    static func generateTestExam(
        cards: [CardSnapshot],
        questionCount: Int = 10,
        includeTrueFalse: Bool = true,
        includeMultipleChoice: Bool = true,
        includeWritten: Bool = true
    ) -> [TestExamQuestion] {
        let valid = cards.filter { $0.hasFrontContent && $0.hasBackContent }
        guard !valid.isEmpty else { return [] }

        var enabledKinds: [TestQuestionKind] = []
        if includeTrueFalse && valid.count >= 2 { enabledKinds.append(.trueFalse) }
        if includeMultipleChoice && valid.count >= 2 { enabledKinds.append(.multipleChoice) }
        if includeWritten { enabledKinds.append(.written) }

        guard !enabledKinds.isEmpty else { return [] }

        let selectedCards = Array(valid.shuffled().prefix(max(1, min(questionCount, valid.count))))
        let mcLookup = Dictionary(
            uniqueKeysWithValues: generateMultipleChoice(cards: valid, direction: .frontToBack).map { ($0.cardID, $0) }
        )

        var questions: [TestExamQuestion] = []
        for (idx, card) in selectedCards.enumerated() {
            var kind = enabledKinds[idx % enabledKinds.count]
            if kind == .written && card.trimmedTerm.isEmpty {
                if valid.count >= 2 && includeMultipleChoice {
                    kind = .multipleChoice
                } else if valid.count >= 2 && includeTrueFalse {
                    kind = .trueFalse
                } else {
                    continue
                }
            }

            switch kind {
            case .trueFalse:
                let shouldBeTrue = Bool.random()
                let displayedCard: CardSnapshot
                if shouldBeTrue {
                    displayedCard = card
                } else {
                    displayedCard = valid.filter { $0.id != card.id }.randomElement() ?? card
                }
                let actualMatch = displayedCard.id == card.id
                questions.append(
                    TestExamQuestion(
                        id: UUID(),
                        cardID: card.id,
                        kind: .trueFalse,
                        promptText: card.trimmedTerm,
                        promptImageFile: card.frontImageFile,
                        proposedAnswerText: displayedCard.trimmedDefinition,
                        proposedAnswerImageFile: displayedCard.backImageFile,
                        expectedBoolAnswer: actualMatch,
                        options: [],
                        correctOptionID: nil,
                        expectedWrittenAnswer: nil
                    )
                )

            case .multipleChoice:
                if let mc = mcLookup[card.id] {
                    questions.append(
                        TestExamQuestion(
                            id: UUID(),
                            cardID: card.id,
                            kind: .multipleChoice,
                            promptText: mc.promptText,
                            promptImageFile: mc.promptImageFile,
                            proposedAnswerText: nil,
                            proposedAnswerImageFile: nil,
                            expectedBoolAnswer: nil,
                            options: mc.options,
                            correctOptionID: mc.correctOptionID,
                            expectedWrittenAnswer: nil
                        )
                    )
                }

            case .written:
                questions.append(
                    TestExamQuestion(
                        id: UUID(),
                        cardID: card.id,
                        kind: .written,
                        promptText: card.trimmedDefinition,
                        promptImageFile: card.backImageFile,
                        proposedAnswerText: nil,
                        proposedAnswerImageFile: nil,
                        expectedBoolAnswer: nil,
                        options: [],
                        correctOptionID: nil,
                        expectedWrittenAnswer: card.trimmedTerm
                    )
                )
            }
        }
        return questions
    }

    static func gradeTestExam(
        questions: [TestExamQuestion],
        answers: [UUID: TestUserAnswer]
    ) -> TestExamResult {
        var graded: [TestGradedItem] = []
        var correctCount = 0

        for question in questions {
            let userAnswer = answers[question.id]
            switch question.kind {
            case .trueFalse:
                let expected = question.expectedBoolAnswer ?? true
                let chosen: Bool?
                if case let .trueFalse(val) = userAnswer { chosen = val } else { chosen = nil }
                let isCorrect = chosen == expected
                if isCorrect { correctCount += 1 }
                graded.append(
                    TestGradedItem(
                        id: question.id,
                        question: question,
                        isCorrect: isCorrect,
                        userSummary: chosen.map { $0 ? "正確 (O)" : "錯誤 (X)" } ?? "未作答",
                        correctSummary: expected ? "正確 (O)" : "錯誤 (X)"
                    )
                )

            case .multipleChoice:
                let correctID = question.correctOptionID
                let chosenID: UUID?
                if case let .multipleChoice(id) = userAnswer { chosenID = id } else { chosenID = nil }
                let isCorrect = chosenID != nil && chosenID == correctID
                if isCorrect { correctCount += 1 }
                let chosenText = question.options.first(where: { $0.id == chosenID })?.text ?? "未作答"
                let correctText = question.options.first(where: { $0.id == correctID })?.text ?? ""
                graded.append(
                    TestGradedItem(
                        id: question.id,
                        question: question,
                        isCorrect: isCorrect,
                        userSummary: chosenText,
                        correctSummary: correctText
                    )
                )

            case .written:
                let expected = question.expectedWrittenAnswer ?? ""
                let typed: String
                if case let .written(text) = userAnswer { typed = text } else { typed = "" }
                let isCorrect = evaluateWrittenAnswer(userAnswer: typed, expectedTerm: expected)
                if isCorrect { correctCount += 1 }
                graded.append(
                    TestGradedItem(
                        id: question.id,
                        question: question,
                        isCorrect: isCorrect,
                        userSummary: typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未作答" : typed,
                        correctSummary: expected
                    )
                )
            }
        }

        return TestExamResult(items: graded, correctCount: correctCount, totalCount: questions.count)
    }
}
