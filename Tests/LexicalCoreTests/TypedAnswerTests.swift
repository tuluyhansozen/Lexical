import Testing
@testable import LexicalCore

struct TypedAnswerTests {
    @Test(arguments: [
        ("visible", TypedAnswer.correct),
        (" Visible ", .correct),
        ("visibel", .oneLetterOff),
        ("visble", .oneLetterOff),
        ("vissible", .oneLetterOff),
        ("vizible", .oneLetterOff),
        ("vizble", .wrong),
        ("visual", .wrong),
        ("", .wrong)
    ])
    func marksSpelling(typed: String, expected: TypedAnswer) {
        #expect(TypedAnswer(typed, for: .test(text: "visible")) == expected)
    }

    @Test func acceptsBritishAndAmericanSpelling() {
        let word = Word.test(text: "color", alsoSpelled: "colour")
        #expect(TypedAnswer("color", for: word) == .correct)
        #expect(TypedAnswer("colour", for: word) == .correct)
    }

    @Test func knowsWordsThatFitToo() {
        let word = Word.test(text: "huge", similar: ["enormous"])
        #expect(word.isSimilar(to: "Enormous "))
        #expect(!word.isSimilar(to: "huge"))
        #expect(!word.isSimilar(to: "tiny"))
    }

    @Test func shortWordsHaveNoSlip() {
        #expect(TypedAnswer("sit", for: .test(text: "set")) == .wrong)
    }
}
