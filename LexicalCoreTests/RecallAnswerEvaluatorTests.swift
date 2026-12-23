import XCTest
@testable import LexicalCore

final class RecallAnswerEvaluatorTests: XCTestCase {
    private let accepted = ["spectator", "onlooker"]

    func testEmptyInputIsEmptyNotIncorrect() {
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("", accepting: accepted), .empty)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("   \n", accepting: accepted), .empty)
    }

    func testNormalizesCaseWhitespacePunctuationAndDiacritics() {
        for input in ["spectator", "Spectator", "  spectator ", "spectator!", "SPECTATOR.", "spéctàtor", "spe\u{301}ctator"] {
            XCTAssertEqual(RecallAnswerEvaluator.evaluate(input, accepting: accepted), .correct, input)
        }
    }

    func testAcceptsConfiguredSynonyms() {
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("Onlooker", accepting: accepted), .correct)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("onlooker", accepting: ["spectator"]), .incorrect)
    }

    func testOneTypoIsCloseButUnrelatedTextIsIncorrect() {
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spectater", accepting: accepted), .close)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spectatr", accepting: accepted), .close)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("banana", accepting: accepted), .incorrect)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spectacle", accepting: accepted), .incorrect, "two edits away")
    }

    func testShortWordsGetNoTypoTolerance() {
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spce", accepting: ["spec"]), .incorrect)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spe", accepting: ["spec"]), .incorrect)
        XCTAssertEqual(RecallAnswerEvaluator.evaluate("spec", accepting: ["spec"]), .correct)
    }
}
