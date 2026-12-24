import Foundation
import Testing
@testable import LexicalCore

struct WordCatalogTests {
    @Test func builtInWordsAreComplete() throws {
        let words = try WordCatalog.builtIn().words
        #expect(words.count > 1_900)
        #expect(Set(words.map(\.id)).count == words.count)
        #expect(Set(words.map(\.text)).count == words.count)

        for word in words {
            #expect(["A2", "B1", "B2", "C1", "C2"].contains(word.level), "\(word.text)")
            #expect(!word.pronunciation.isEmpty, "\(word.text)")
            #expect(!word.meaning.isEmpty, "\(word.text)")
            #expect(!word.examples.isEmpty, "\(word.text)")
            for example in word.examples {
                #expect(example.parts.word.lowercased() == word.text.lowercased(), "\(example.text)")
            }
        }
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

    @Test func levelStaysInsideTheList() {
        let catalog = WordCatalog.test(count: 5)
        #expect(catalog.rank(from: 30, movedBy: 1) == 40)
        #expect(catalog.rank(from: 30, movedBy: 100) == 50)
        #expect(catalog.rank(from: 30, movedBy: -100) == 10)
    }
}
