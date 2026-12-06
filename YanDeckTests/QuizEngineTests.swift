import XCTest
@testable import YanDeck

final class QuizEngineTests: XCTestCase {
    func testMultipleChoiceGuardsLowCardCounts() {
        let single = [CardSnapshot(term: "apple", definition: "蘋果")]
        XCTAssertTrue(QuizEngine.generateMultipleChoice(cards: []).isEmpty)
        XCTAssertTrue(QuizEngine.generateMultipleChoice(cards: single).isEmpty)

        let twoCards = [
            CardSnapshot(term: "apple", definition: "蘋果"),
            CardSnapshot(term: "banana", definition: "香蕉")
        ]
        let mc2 = QuizEngine.generateMultipleChoice(cards: twoCards)
        XCTAssertEqual(mc2.count, 2)
        XCTAssertEqual(mc2.first?.options.count, 2)

        let sixCards = (1...6).map { CardSnapshot(term: "word\($0)", definition: "def\($0)") }
        let mc6 = QuizEngine.generateMultipleChoice(cards: sixCards)
        XCTAssertEqual(mc6.count, 6)
        XCTAssertTrue(mc6.allSatisfy { $0.options.count == 4 })
    }

    func testWritableFilterSkipsImageOnlyFrontCardsAndEvaluatesLeniently() {
        let imageOnly = CardSnapshot(term: "   ", definition: "心臟解剖圖", frontImageFile: "heart.jpg")
        let normal = CardSnapshot(term: "Ephemeral!", definition: "短暫的")
        let writable = QuizEngine.filterWritableCards([imageOnly, normal])

        XCTAssertEqual(writable.count, 1)
        XCTAssertEqual(writable.first?.id, normal.id)

        XCTAssertTrue(QuizEngine.evaluateWrittenAnswer(userAnswer: "  ephemeral ", expectedTerm: "Ephemeral!"))
        XCTAssertFalse(QuizEngine.evaluateWrittenAnswer(userAnswer: "ephemeral", expectedTerm: "Ephemeral!", strictPunctuation: true))
    }

    func testMatchTilesRequireAtLeastTwoCardsAndCapAtMaxPairs() {
        let one = [CardSnapshot(term: "A", definition: "1")]
        XCTAssertTrue(QuizEngine.generateMatchTiles(cards: one).isEmpty)

        let eight = (1...8).map { CardSnapshot(term: "T\($0)", definition: "D\($0)") }
        let tiles = QuizEngine.generateMatchTiles(cards: eight, maxPairs: 6)
        XCTAssertEqual(tiles.count, 12)
        XCTAssertEqual(Set(tiles.map(\.pairID)).count, 6)
    }

    func testExamGenerationAndGrading() {
        let cards = (1...5).map { CardSnapshot(term: "term\($0)", definition: "def\($0)") }
        let exam = QuizEngine.generateTestExam(cards: cards, questionCount: 4)
        XCTAssertEqual(exam.count, 4)

        var answers: [UUID: TestUserAnswer] = [:]
        for q in exam {
            switch q.kind {
            case .trueFalse:
                answers[q.id] = .trueFalse(q.expectedBoolAnswer ?? true)
            case .multipleChoice:
                if let cid = q.correctOptionID {
                    answers[q.id] = .multipleChoice(cid)
                }
            case .written:
                answers[q.id] = .written(q.expectedWrittenAnswer ?? "")
            }
        }
        let result = QuizEngine.gradeTestExam(questions: exam, answers: answers)
        XCTAssertEqual(result.scorePercentage, 100)
        XCTAssertTrue(result.wrongCardIDs.isEmpty)
    }
}
