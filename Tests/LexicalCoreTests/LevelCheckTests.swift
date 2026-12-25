import Testing
@testable import LexicalCore

struct LevelCheckTests {
    private let catalog = WordCatalog.test(count: 1_600)

    @Test func hasOneMadeUpWordInEachRound() {
        var check = LevelCheck(catalog: catalog)
        var kinds: [Bool] = []
        while let question = check.currentQuestion {
            kinds.append(question.isMadeUp)
            check.answer(knowsWord: false)
        }
        #expect(kinds.count == LevelCheck.questionCount)
        for start in stride(from: 0, to: kinds.count, by: 4) {
            #expect(kinds[start..<start + 4].filter(\.self).count == 1)
        }
    }

    @Test(arguments: [1, 400, 900, 1_600])
    func findsTheLearnersLevel(knownWords: Int) throws {
        var check = LevelCheck(catalog: catalog)
        while let question = check.currentQuestion {
            let id = Int(question.text.dropFirst(4)) ?? .max
            check.answer(knowsWord: !question.isMadeUp && id <= knownWords)
        }
        // Four rounds narrow 1,600 words down to 100.
        #expect(abs(check.levelRank / 10 - knownWords) <= 120)
    }

    @Test func claimingEveryWordDoesNotRaiseTheLevel() {
        var check = LevelCheck(catalog: catalog)
        while !check.isFinished { check.answer(knowsWord: true) }
        #expect(check.levelRank == 10)
    }
}
