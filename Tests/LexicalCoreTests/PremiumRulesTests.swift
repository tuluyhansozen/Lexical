import Foundation
import Testing
@testable import LexicalCore

/// What Premium changes in the routine, and what stays when it ends.
@MainActor
struct PremiumRulesTests {
    @Test func premiumStartsAtTenWordsADay() throws {
        let learner = try TestLearner()
        #expect(learner.store.newWordsPerDay == 5)
        learner.store.isPremium = true
        #expect(learner.store.newWordsPerDay == 10)
        #expect(learner.store.newWords.count == 10)
    }

    @Test func premiumLearnersCanChooseTwentyWords() throws {
        let learner = try TestLearner()
        learner.store.isPremium = true
        try learner.store.setNewWordsPerDay(20)
        for _ in 1...20 { try learner.learnNewWord() }
        #expect(learner.store.newWords.isEmpty)
        #expect(learner.store.newWordsAddedToday == 20)

        try learner.restart()
        learner.store.isPremium = true
        #expect(learner.store.newWordsPerDay == 20)
    }

    @Test func everyWordStaysWhenPremiumEnds() throws {
        let learner = try TestLearner()
        learner.store.isPremium = true
        try learner.store.setNewWordsPerDay(20)
        for _ in 1...20 { try learner.learnNewWord() }

        learner.store.isPremium = false
        learner.skip(days: 1)
        #expect(learner.store.newWordsPerDay == 5)
        #expect(learner.store.count(of: .learning) == 20)
        #expect(learner.store.todaysReviews.count == 20)
        for word in learner.store.todaysReviews { try learner.review(word, .good) }
        #expect(learner.store.newWords.count == 5)
    }

    @Test func endingPremiumAfterTenWordsOffersNoMoreThatDay() throws {
        let learner = try TestLearner()
        learner.store.isPremium = true
        for _ in 1...10 { try learner.learnNewWord() }
        learner.store.isPremium = false
        #expect(learner.store.newWordsLeft == 0)
        #expect(learner.store.newWords.isEmpty)
    }

    @Test func reviewTimeGrowsWithTheWordsADay() throws {
        let learner = try TestLearner()
        let minutes = Limits.premiumNewWordsChoices.map(learner.store.reviewMinutes)
        #expect(minutes == [5, 10, 14, 19])
    }
}
