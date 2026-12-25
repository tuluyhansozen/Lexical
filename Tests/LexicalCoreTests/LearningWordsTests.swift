import Foundation
import Testing
@testable import LexicalCore

/// Choosing new words and practicing them on the first day.
@MainActor
struct LearningWordsTests {
    @Test func offersFiveWordsADay() throws {
        let learner = try TestLearner()
        #expect(learner.store.newWords.map(\.id) == [1, 2, 3, 4, 5])

        for _ in 1...5 { try learner.learnNewWord() }
        #expect(learner.store.newWords.isEmpty)
        #expect(!learner.store.hasWorkToday)

        learner.skip(days: 1)
        #expect(learner.store.newWords.map(\.id) == [6, 7, 8, 9, 10])
    }

    @Test func refusesASixthWord() throws {
        let learner = try TestLearner()
        for _ in 1...5 { try learner.learnNewWord() }
        #expect(throws: LearningError.dailyLimitReached) {
            try learner.store.add(.test(id: 50))
        }
        #expect(learner.store.status(of: .test(id: 50)) == nil)
    }

    @Test func removingAWordDoesNotFreeItsPlace() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        try learner.store.skip(word)
        #expect(learner.store.newWordsLeft == 4)
    }

    @Test func skippedWordsAreReplacedAndNeverOfferedAgain() throws {
        let learner = try TestLearner()
        try learner.store.skip(.test(id: 1))
        #expect(learner.store.newWords.map(\.id) == [2, 3, 4, 5, 6])
        learner.skip(days: 300)
        #expect(!learner.store.newWords.contains(.test(id: 1)))
        #expect(learner.store.todaysReviews.isEmpty)
    }

    @Test func practiceEndsAfterTwoRecalls() throws {
        let learner = try TestLearner()
        let word = Word.test(id: 1)
        try learner.store.add(word)
        #expect(learner.store.wordsToPractice == [word])

        try learner.store.recordPractice(word, recalled: true)
        try learner.store.recordPractice(word, recalled: false)
        #expect(learner.store.needsPractice(word))
        try learner.store.recordPractice(word, recalled: true)
        #expect(!learner.store.needsPractice(word))

        #expect(learner.store.todaysReviews.isEmpty)
        #expect(learner.store.dueTomorrow == 1)
        learner.skip(days: 1)
        #expect(learner.store.todaysReviews == [word])
    }

    @Test func firstTryDecidesHowSoonLaterReviewsCome() throws {
        let learner = try TestLearner()
        let easy = Word.test(id: 1), difficult = Word.test(id: 2)
        for word in [easy, difficult] { try learner.store.add(word) }
        try learner.store.recordPractice(difficult, recalled: false)
        try learner.practice(easy)
        try learner.practice(difficult)
        learner.skip(days: 1)

        let easyDays = try #require(learner.store.daysUntilReview(of: easy, rating: .good))
        let difficultDays = try #require(learner.store.daysUntilReview(of: difficult, rating: .good))
        #expect(easyDays > difficultDays)
    }

    @Test func unfinishedPracticeWaitsForTheNextVisit() throws {
        let learner = try TestLearner()
        try learner.store.add(.test(id: 1))
        learner.skip(days: 3)
        #expect(learner.store.wordsToPractice.map(\.id) == [1])
        #expect(learner.store.todaysReviews.isEmpty)
    }

    @Test func knownWordComesBackOnceAfterAWeek() throws {
        let learner = try TestLearner()
        let word = Word.test(id: 1)
        try learner.store.markAlreadyKnown(word)
        #expect(learner.store.newWordsLeft == 5)

        learner.skip(days: 6)
        #expect(learner.store.todaysReviews.isEmpty)
        learner.skip(days: 1)
        #expect(learner.store.todaysReviews == [word])
        #expect(learner.store.daysUntilReview(of: word, rating: .good) == nil)

        try learner.review(word, .good)
        #expect(learner.store.status(of: word) == .alreadyKnown)
        learner.skip(days: 500)
        #expect(learner.store.todaysReviews.isEmpty)
    }

    @Test func failedCheckOfAKnownWordStartsLearningIt() throws {
        let learner = try TestLearner()
        let word = Word.test(id: 1)
        try learner.store.markAlreadyKnown(word)
        learner.skip(days: 7)
        try learner.review(word, .again)
        #expect(learner.store.status(of: word) == .learning)
        #expect(!learner.store.needsPractice(word))
        learner.skip(days: 1)
        #expect(learner.store.todaysReviews == [word])
    }

    @Test func levelFollowsKnownAndForgottenWords() throws {
        let learner = try TestLearner(levelRank: 500)
        try learner.store.markAlreadyKnown(.test(id: 50))
        #expect(learner.store.levelRank == 600)

        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        try learner.review(word, .again)
        #expect(learner.store.levelRank == 570)
    }

    @Test func aRemovedWordStartsAgainWhenAdded() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        try learner.review(word, .good)
        try learner.store.skip(word)
        learner.skip(days: 30)
        #expect(learner.store.todaysReviews.isEmpty)

        try learner.store.add(word)
        #expect(learner.store.wordsToPractice == [word])
    }
}
