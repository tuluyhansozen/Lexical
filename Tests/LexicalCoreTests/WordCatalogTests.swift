import Foundation
import Testing
@testable import LexicalCore

struct WordCatalogTests {
    @Test func builtInWordsAreComplete() throws {
        let words = try WordCatalog.builtIn().words
        #expect(words.count >= 2_000)
        #expect(Set(words.map(\.id)).count == words.count)
        #expect(Set(words.map(\.text)).count == words.count)

        let levels = words.map(\.level)
        #expect(Set(levels) == ["B1", "B2", "C1", "C2"])
        #expect(levels == levels.sorted(), "Harder levels come later")

        for word in words {
            #expect(word.pronunciation.count > 2, "\(word.text)")
            #expect(!word.meaning.isEmpty, "\(word.text)")
            #expect(!word.meaning.lowercased().split(separator: " ").contains(Substring(word.text)), "\(word.text)")
            #expect(!word.isSimilar(to: word.text), "\(word.text)")
            #expect(word.examples.count == 2, "\(word.text)")
            for example in word.examples {
                #expect(example.parts.word.lowercased() == word.text.lowercased(), "\(example.text)")
            }
        }
    }

    @Test func builtInFamiliesAreComplete() throws {
        let catalog = try WordCatalog.builtIn()
        #expect(catalog.families.count >= 52, "A free learner's first year needs a family a week")
        #expect(Set(catalog.families.map(\.id)).count == catalog.families.count)

        for family in catalog.families {
            #expect(!family.root.isEmpty && !family.meaning.isEmpty)
            #expect(family.wordIDs.count >= 3, "\(family.root)")
            #expect(catalog.words(in: family).count == family.wordIDs.count, "\(family.root)")
        }
        let wordIDs = catalog.families.flatMap(\.wordIDs)
        #expect(Set(wordIDs).count == wordIDs.count, "A word is in two families")
    }

    @Test func noMadeUpWordIsReal() throws {
        let words = Set(try WordCatalog.builtIn().words.map(\.text))
        #expect(words.isDisjoint(with: MadeUpWords.all))
    }

    @Test func exampleKeepsPunctuationOutsideTheGap() {
        let parts = Example(text: "It was “evident”, she said.", gap: 2).parts
        #expect(parts.before == "It was “")
        #expect(parts.word == "evident")
        #expect(parts.after == "”, she said.")
    }

    @Test func suggestionsGoUpFromTheLevelThenDown() {
        let catalog = WordCatalog.test(count: 5)
        let ids = catalog.suggestions(from: 30, excluding: [4], limit: 10).map(\.id)
        #expect(ids == [3, 5, 2, 1])
    }

    @Test func suggestionsTakeOneWordFromAFamily() {
        let used = WordFamily.test(id: 1, wordIDs: [1, 6])
        let catalog = WordCatalog.test(count: 8, families: [used, .test(id: 2, wordIDs: [2, 3, 7])])
        let ids = catalog.suggestions(from: 10, excluding: [], usedFamilies: [used], limit: 3).map(\.id)
        #expect(ids == [2, 4, 5])
    }

    @Test func levelIsThatOfTheWordsOnOffer() {
        let words: [Word] = [.test(id: 1, level: "B1"), .test(id: 2, level: "B2"), .test(id: 3, level: "C1")]
        let catalog = WordCatalog(words: words)
        #expect(catalog.level(atRank: 0) == "B1")
        #expect(catalog.level(atRank: 11) == "B2")
        #expect(catalog.level(atRank: 30) == "C1")
        #expect(catalog.level(atRank: 99) == "C1")
    }

    @Test func meaningChoicesAreOfTheSameKindAndNotSimilar() {
        let word = Word.test(id: 1, similar: ["word2"])
        let others: [Word] = [
            .test(id: 2),
            .test(id: 3, type: .verb),
            .test(id: 4, similar: ["word1"]),
            .test(id: 5),
            .test(id: 6)
        ]
        #expect(WordCatalog(words: [word] + others).meaningChoices(for: word).map(\.id) == [1, 5, 6])
    }

    @Test func levelStaysInsideTheList() {
        let catalog = WordCatalog.test(count: 5)
        #expect(catalog.rank(from: 30, movedBy: 1) == 40)
        #expect(catalog.rank(from: 30, movedBy: 100) == 50)
        #expect(catalog.rank(from: 30, movedBy: -100) == 10)
    }
}
