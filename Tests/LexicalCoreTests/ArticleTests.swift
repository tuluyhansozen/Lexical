import Foundation
import Testing
@testable import LexicalCore

struct ArticleTests {
    private let article = Article(
        id: UUID(),
        title: "A morning in the garden",
        paragraphs: [
            "It was early. “Anna studies the forecast,” said Tom.",
            "The baker’s shop was open, so she stopped there. She studied the menu."
        ],
        words: [
            Article.LearningWord(id: 1, forms: ["studies", "studied"]),
            Article.LearningWord(id: 2, forms: ["forecast"]),
            Article.LearningWord(id: 3, forms: ["baker's"]),
            Article.LearningWord(id: 4, forms: ["missing"])
        ]
    )

    @Test func findsTheLearnersWords() {
        #expect(article.learningWordID(for: "Studied") == 1)
        #expect(article.learningWordID(for: "baker’s") == 3)
        #expect(article.learningWordID(for: "menu") == nil)
    }

    @Test func takesTheRecallCheckFromTheArticlesOwnSentences() throws {
        let first = try #require(article.example(ofWordWithID: 1))
        #expect(first.parts.word == "studies")
        #expect(first.text == "“Anna studies the forecast,” said Tom.")
        #expect(article.example(ofWordWithID: 2)?.parts.word == "forecast")
        #expect(article.example(ofWordWithID: 3)?.parts.after == " shop was open, so she stopped there.")
        #expect(article.example(ofWordWithID: 4) == nil)
        #expect(article.example(ofWordWithID: 5) == nil)
    }

    @Test func readsTheServersAnswer() throws {
        let answer = """
        {"id": "4a1f6f0e-6f0f-4d0e-9d55-0b2f5a3c7c11", "level": "B1", "title": "Bread", "paragraphs": ["One."],
        "words": [{"id": 12, "forms": ["bread"]}], "nextAt": "2027-01-01T10:00:00.000Z"}
        """
        let article = try JSONDecoder().decode(Article.self, from: Data(answer.utf8))
        #expect(article.title == "Bread")
        #expect(article.words == [Article.LearningWord(id: 12, forms: ["bread"])])
    }

    @Test(arguments: [
        ("studies", "study"), ("Aware", "aware"), ("colour", "color"), ("stopped", "stop"), ("hoping", "hope"),
        ("wolves", "wolf"), ("left", "leave"), ("study’s", "study"), ("evening", nil), ("every", nil)
    ])
    func findsTheEntryOfAWrittenWord(written: String, entry: String?) {
        let texts = ["study", "aware", "stop", "hope", "hop", "wolf", "leave", "even"]
        let words = texts.enumerated().map { Word.test(id: $0, text: $1) }
            + [.test(id: 100, text: "color", alsoSpelled: "colour")]
        let catalog = WordCatalog(words: words, irregularWords: [["leave", "left"]])
        #expect(catalog.word(writtenAs: written)?.text == entry)
    }

    @Test func theBuiltInListKnowsIrregularForms() throws {
        let catalog = try WordCatalog.builtIn()
        #expect(catalog.irregularForms["taken"] == ["take"])
        #expect(catalog.irregularForms["lay"] == ["lie"])
    }
}
