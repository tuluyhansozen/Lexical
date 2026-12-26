import Foundation
import Testing
@testable import LexicalCore

/// Which words go into an article, which articles are open and what the recall
/// check after reading does.
@MainActor
struct SavedArticleTests {
    @Test func theFirstArticleNeedsFiveWords() throws {
        let learner = try TestLearner()
        #expect(learner.store.wordsUntilFirstArticle == 5)
        for _ in 1...4 { try learner.learnNewWord() }
        #expect(learner.store.wordsUntilFirstArticle == 1)
        try learner.learnNewWord()
        #expect(learner.store.wordsUntilFirstArticle == 0)
        #expect(learner.store.wordsForNextArticle.count == 5)
    }

    @Test func anArticleUsesTheEightWordsWithTheNearestReviews() throws {
        let learner = try TestLearner()
        var early: [Word] = []
        for _ in 1...5 { early.append(try learner.learnNewWord()) }
        learner.skip(days: 1)
        for word in early { try learner.review(word, .easy) }
        var late: [Word] = []
        for _ in 1...5 { late.append(try learner.learnNewWord()) }

        let chosen = learner.store.wordsForNextArticle
        #expect(chosen.count == 8)
        #expect(Set(late).isSubset(of: chosen))
    }

    @Test(arguments: [(10, "B1"), (5_000, "B2"), (9_000, "C1"), (60_000, "C2")])
    func theLevelFollowsTheWordsOnOffer(rank: Int, level: String) throws {
        #expect(try TestLearner(levelRank: rank).store.articleLevel == level)
    }

    @Test func onlyTheNewestArticleIsOpenWithoutPremium() throws {
        let learner = try TestLearner()
        let first = try receiveArticle(learner, wordIDs: [1])
        learner.skip(days: 7)
        let second = try receiveArticle(learner, wordIDs: [2])
        #expect(learner.store.articles == [second, first])
        #expect(learner.store.isOpen(second))
        #expect(!learner.store.isOpen(first))
        learner.store.isPremium = true
        #expect(learner.store.isOpen(first))
    }

    @Test func theNextArticleComesSoonerWithPremium() throws {
        let learner = try TestLearner()
        #expect(learner.store.nextArticleAt == nil)
        try receiveArticle(learner, wordIDs: [1])
        #expect(learner.store.nextArticleAt == learner.now.addingTimeInterval(6 * 86_400))
        learner.skip(days: 1)
        #expect(learner.store.nextArticleAt != nil)
        learner.store.isPremium = true
        #expect(learner.store.nextArticleAt == nil)
        learner.store.isPremium = false
        learner.skip(days: 5)
        #expect(learner.store.nextArticleAt == nil)
    }

    @Test func receivingAnArticleAgainKeepsOne() throws {
        let learner = try TestLearner()
        let article = try receiveArticle(learner, wordIDs: [1])
        try learner.store.finishCheck(of: article)
        try learner.store.save(article, nextWithoutPremium: .distantFuture, nextWithPremium: .distantFuture)
        #expect(learner.store.articles == [article])
        #expect(learner.store.isChecked(article))
        #expect(learner.store.nextArticleAt == .distantFuture)
    }

    @Test func articlesAreThereAfterARestartUntilTheLearnerDeletesThem() throws {
        let learner = try TestLearner()
        let article = try receiveArticle(learner, wordIDs: [1, 2])
        try learner.store.finishCheck(of: article)
        try learner.restart()
        #expect(learner.store.articles == [article])
        #expect(learner.store.isChecked(article))

        try learner.store.deleteAllData()
        try learner.restart()
        #expect(learner.store.articles.isEmpty)
        #expect(learner.store.nextArticleAt == nil)
    }

    @Test func theCheckCountsAsAReviewOnceADay() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        #expect(!learner.store.countsAfterReading(word))
        learner.skip(days: 1)
        try learner.review(word, .easy)
        #expect(!learner.store.countsAfterReading(word))
        let planned = try #require(learner.store.nextReview(of: word))

        learner.skip(days: 1)
        #expect(!learner.store.isDue(word))
        #expect(learner.store.countsAfterReading(word))
        try learner.store.reviewAfterReading(word, rating: .good, seconds: 5)
        let moved = try #require(learner.store.nextReview(of: word))
        #expect(moved > planned)

        try learner.store.reviewAfterReading(word, rating: .again, seconds: 5)
        #expect(learner.store.nextReview(of: word) == moved)
        #expect(learner.store.reviewHistory(dayCount: 1).first?.count == 1)
    }

    @Test func aWordForgottenAfterReadingComesBackSoon() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        try learner.review(word, .easy)
        let planned = try #require(learner.store.nextReview(of: word))
        learner.skip(days: 1)
        try learner.store.reviewAfterReading(word, rating: .again, seconds: 5)
        #expect(try #require(learner.store.nextReview(of: word)) < planned)
    }

    @Test func theCheckLeavesOutRemovedWords() throws {
        let learner = try TestLearner()
        let kept = try learner.learnNewWord()
        let removed = try learner.learnNewWord()
        try learner.store.skip(removed)
        let article = try receiveArticle(learner, wordIDs: [kept.id, removed.id, 9_999])
        #expect(learner.store.wordsToCheck(after: article) == [kept])
        #expect(!learner.store.countsAfterReading(removed))
    }

    @Test func meaningChoicesLeaveOutTheFamily() {
        let family = WordFamily.test(id: 1, wordIDs: [5, 6])
        let choices = WordCatalog.test(count: 20, families: [family]).meaningChoices(for: .test(id: 5))
        #expect(choices.map(\.id) == [5, 4, 3])
    }

    /// Saves an article that uses the words with these IDs.
    @discardableResult
    private func receiveArticle(_ learner: TestLearner, wordIDs: [Int]) throws -> Article {
        let article = Article(
            id: UUID(),
            title: "Title",
            paragraphs: wordIDs.map { "This is word\($0) here." },
            words: wordIDs.map { Article.LearningWord(id: $0, forms: ["word\($0)"]) }
        )
        try learner.store.save(
            article,
            nextWithoutPremium: learner.now.addingTimeInterval(6 * 86_400),
            nextWithPremium: learner.now.addingTimeInterval(86_400)
        )
        return article
    }
}
