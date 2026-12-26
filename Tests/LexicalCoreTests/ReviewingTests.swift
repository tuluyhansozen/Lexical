import Foundation
import Testing
@testable import LexicalCore

/// When words come back, and how much fits in a day.
@MainActor
struct ReviewingTests {
    @Test func reviewsAreDueByCalendarDay() throws {
        let learner = try TestLearner()
        learner.setTime(hour: 23, minute: 50)
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        learner.setTime(hour: 0, minute: 5)
        #expect(learner.store.todaysReviews == [word])
    }

    @Test func aDayWithTheClockChangeIsStillOneDay() throws {
        let learner = try TestLearner()
        learner.skip(days: 27)
        #expect(TestLearner.calendar.component(.day, from: learner.now) == 28)
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        #expect(learner.store.todaysReviews == [word])
        try learner.review(word, .good)
        #expect(learner.store.reviewHistory(dayCount: 1).first?.count == 1)
    }

    @Test func onlyTheFirstAnswerOfTheDayCounts() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        try learner.review(word, .again)
        let planned = learner.store.nextReview(of: word)
        #expect(!learner.store.isDue(word))

        try learner.review(word, .easy)
        #expect(learner.store.nextReview(of: word) == planned)
        #expect(learner.store.reviewHistory(dayCount: 1).first?.count == 1)
    }

    @Test func theButtonsShowTheRealInterval() throws {
        for rating in Rating.allCases {
            let learner = try TestLearner()
            let word = try learner.learnNewWord()
            learner.skip(days: 1)
            let days = try #require(learner.store.daysUntilReview(of: word, rating: rating))
            try learner.review(word, rating)
            learner.skip(days: days - 1)
            #expect(learner.store.todaysReviews.isEmpty)
            learner.skip(days: 1)
            #expect(learner.store.todaysReviews == [word])
        }
    }

    @Test func aWordIsKnownOnlyAfterAThirtyDayGap() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)

        while learner.store.status(of: word) == .learning {
            let entry = try #require(learner.store.entries[word.id])
            let gap = learner.store.gapDays(of: entry)
            try learner.review(word, .good)
            #expect((learner.store.status(of: word) == .known) == (gap >= 30))
            if learner.store.status(of: word) == .learning {
                learner.skip(days: try daysToNextReview(of: word, learner))
            }
        }
        #expect(learner.store.longTermRecall == 1)

        learner.skip(days: try daysToNextReview(of: word, learner))
        #expect(learner.store.todaysReviews == [word])
        try learner.review(word, .again)
        #expect(learner.store.status(of: word) == .learning)
        #expect(learner.store.longTermRecall == 0.5)
    }

    @Test func asksForTypingOnEverySecondLongReview() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        var asked: [Bool] = []
        for _ in 1...8 {
            let typing = learner.store.asksForTyping(word)
            let entry = try #require(learner.store.entries[word.id])
            if learner.store.gapDays(of: entry) >= 21 {
                asked.append(typing)
            } else {
                #expect(!typing)
            }
            try learner.review(word, .good)
            learner.skip(days: try daysToNextReview(of: word, learner))
        }
        #expect(asked.count >= 3)
        for (first, second) in zip(asked, asked.dropFirst()) { #expect(first != second) }
    }

    @Test func examplesTakeTurnsForRecallingAndForTyping() throws {
        let learner = try TestLearner()
        let word = try #require(learner.store.newWords.first)
        try learner.store.add(word)
        #expect(learner.store.example(for: word) == word.examples[0])
        try learner.store.recordPractice(word, recalled: true)
        #expect(learner.store.example(for: word) == word.examples[1])
        try learner.practice(word)

        var shown: [Example?] = []
        for _ in 1...8 {
            learner.skip(days: try daysToNextReview(of: word, learner))
            shown.append(learner.store.example(for: word))
            try learner.review(word, .good)
        }
        for reviews in [stride(from: 0, to: 8, by: 2), stride(from: 1, to: 8, by: 2)] {
            let examples = reviews.map { shown[$0] }
            #expect(zip(examples, examples.dropFirst()).allSatisfy { $0 != $1 })
        }
    }

    @Test func reviewsAreCappedByTheDailyTimeAndSpreadOut() throws {
        let learner = try TestLearner()
        try learner.store.setMinutesPerDay(5)
        // 5 minutes at 8 seconds each fit 37 reviews.
        for _ in 1...20 {
            for _ in 1...5 where !learner.store.newWords.isEmpty { try learner.learnNewWord() }
            learner.skip(days: 1)
        }
        learner.skip(days: 60)

        let total = learner.store.entries.count
        #expect(total > 37)
        #expect(learner.store.todaysReviews.count == 37)
        #expect(learner.store.areNewWordsPaused)
        #expect(learner.store.newWords.isEmpty)
        #expect(learner.store.dueTomorrow == total - 37)

        for word in learner.store.todaysReviews { try learner.review(word, .good) }
        #expect(learner.store.todaysReviews.isEmpty)
        #expect(!learner.store.hasWorkToday)
    }

    @Test func theMostForgottenWordComesFirst() throws {
        let learner = try TestLearner()
        let older = try learner.learnNewWord()
        learner.skip(days: 10)
        let newer = try learner.learnNewWord()
        learner.skip(days: 1)
        #expect(learner.store.todaysReviews == [older, newer])
    }

    @Test func aSlowLearnerGetsFewerReviews() throws {
        let learner = try TestLearner()
        #expect(learner.store.reviewsPerDay == 75)
        for _ in 1...4 {
            for _ in 1...5 { try learner.learnNewWord() }
            learner.skip(days: 1)
        }
        learner.skip(days: 30)
        for word in learner.store.todaysReviews { try learner.review(word, .good, seconds: 20) }
        #expect(learner.store.reviewsPerDay == 30)
    }

    private func daysToNextReview(of word: Word, _ learner: TestLearner) throws -> Int {
        let next = try #require(learner.store.nextReview(of: word))
        return TestLearner.calendar.dateComponents([.day], from: learner.store.today, to: next).day ?? 0
    }
}
