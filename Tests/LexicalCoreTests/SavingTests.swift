import Foundation
import Testing
@testable import LexicalCore

/// Progress must survive closing and reopening the app.
@MainActor
struct SavingTests {
    @Test func everythingIsThereAfterARestart() throws {
        let learner = try TestLearner(levelRank: 300)
        try learner.store.setMinutesPerDay(20)
        try learner.store.setReminder(minute: 8 * 60)
        try learner.store.setInterests([.space, .food, .music])
        let word = try learner.learnNewWord()
        try learner.store.markAlreadyKnown(.test(id: 90))
        try learner.store.skip(.test(id: 91))
        try learner.store.add(.test(id: 92))
        learner.skip(days: 1)
        try learner.review(word, .good)
        let level = learner.store.levelRank
        let next = learner.store.nextReview(of: word)

        try learner.restart()
        #expect(learner.store.levelRank == level)
        #expect(learner.store.minutesPerDay == 20)
        #expect(learner.store.reminderMinute == 480)
        #expect(learner.store.interests == [.space, .food, .music])
        #expect(learner.store.status(of: word) == .learning)
        #expect(learner.store.nextReview(of: word) == next)
        #expect(learner.store.status(of: .test(id: 90)) == .alreadyKnown)
        #expect(learner.store.status(of: .test(id: 91)) == .skipped)
        #expect(learner.store.wordsToPractice.map(\.id) == [92])
        #expect(learner.store.reviewHistory(dayCount: 1).first?.count == 1)
    }

    @Test func practiceContinuesAfterARestart() throws {
        let learner = try TestLearner()
        try learner.store.add(.test(id: 1))
        try learner.store.recordPractice(.test(id: 1), recalled: true)
        try learner.restart()
        try learner.store.recordPractice(.test(id: 1), recalled: true)
        #expect(learner.store.wordsToPractice.isEmpty)
    }

    @Test func deletingRemovesEverything() throws {
        let learner = try TestLearner()
        let word = try learner.learnNewWord()
        learner.skip(days: 1)
        try learner.review(word, .good)
        try learner.store.deleteAllData()
        #expect(!learner.store.hasLearner)

        try learner.restart()
        #expect(!learner.store.hasLearner)
        #expect(learner.store.entries.isEmpty)
        #expect(learner.store.reviews.isEmpty)
    }

    @Test func removedWordsTakeUpNoReviews() throws {
        let learner = try TestLearner()
        try learner.store.setMinutesPerDay(30)
        for _ in 1...8 {
            for _ in 1...5 { try learner.learnNewWord() }
            learner.skip(days: 1)
        }
        // 5 minutes fit 37 reviews, as many as there are removed words.
        try learner.store.setMinutesPerDay(5)
        try learner.restart(updatingTo: .withoutTheFirst37Words)
        #expect(Set(learner.store.todaysReviews.map(\.id)) == [38, 39, 40])
        #expect(learner.store.count(of: .learning) == 3)
        #expect(learner.store.dueTomorrow == 0)
        #expect(learner.store.newWords.count == 5)

        // Their progress is still there if they return.
        try learner.restart(updatingTo: .test())
        #expect(learner.store.count(of: .learning) == 40)
    }

    @Test func deletingRemovesTheProgressOfRemovedWordsToo() throws {
        let learner = try TestLearner()
        try learner.learnNewWord()
        try learner.restart(updatingTo: .withoutTheFirst37Words)
        try learner.store.deleteAllData()

        try learner.restart(updatingTo: .test())
        #expect(learner.store.entries.isEmpty)
    }

    @Test func aNewLearnerHasNoProfile() throws {
        let learner = try TestLearner(levelRank: nil)
        #expect(!learner.store.hasLearner)
        #expect(learner.store.newWords.isEmpty)
    }

    /// Two months of use with missed days, restarting the app every day.
    @Test func theRoutineHoldsUpAcrossSkippedDays() throws {
        let learner = try TestLearner()
        try learner.store.setMinutesPerDay(30)
        var added = 0
        for gap in Array(repeating: [1, 1, 3, 1, 7, 2], count: 4).flatMap(\.self) {
            try learner.restart()
            for word in learner.store.todaysReviews {
                try learner.review(word, word.id.isMultiple(of: 7) ? .again : .good)
            }
            #expect(learner.store.todaysReviews.isEmpty)
            while !learner.store.newWords.isEmpty {
                try learner.learnNewWord()
                added += 1
            }
            #expect(!learner.store.hasWorkToday)
            #expect(learner.store.entries.count == added)
            learner.skip(days: gap)
        }
        #expect(added == 24 * 5)
        #expect(learner.store.count(of: .learning) + learner.store.count(of: .known) == added)
    }
}

private extension WordCatalog {
    static let withoutTheFirst37Words = WordCatalog(words: (38...200).map { .test(id: $0) })
}
