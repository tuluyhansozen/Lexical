import Foundation
import Testing
@testable import LexicalCore

/// Word families, and what is open without Premium.
@MainActor
struct ExploreTests {
    private let first = WordFamily.test(id: 1, wordIDs: [101, 102, 103])
    private let second = WordFamily.test(id: 2, wordIDs: [111, 112, 113])
    private let third = WordFamily.test(id: 3, wordIDs: [121, 122, 123])

    private func makeLearner() throws -> TestLearner {
        try TestLearner(catalog: .test(families: [first, second, third]))
    }

    @Test func freeLearnersGetOneFamilyAWeek() throws {
        let learner = try makeLearner()
        #expect(learner.store.familyOfTheWeek == first)
        #expect(learner.store.isOpen(first))
        #expect(!learner.store.isOpen(second))

        learner.skip(days: 6)
        #expect(learner.store.familyOfTheWeek == first)
        learner.skip(days: 1)
        #expect(learner.store.familyOfTheWeek == second)
        #expect(!learner.store.isOpen(first))

        // After the last family the first one opens again.
        learner.skip(days: 14)
        #expect(learner.store.familyOfTheWeek == first)
    }

    @Test func theNextFamilyOpensAWeekAfterTheLastOne() throws {
        let learner = try makeLearner()
        learner.skip(days: 9)
        let day = try #require(learner.store.nextFamilyDay)
        let daysLeft = TestLearner.calendar.dateComponents([.day], from: learner.store.today, to: day).day
        #expect(daysLeft == 5)
    }

    @Test func premiumOpensEveryFamily() throws {
        let learner = try makeLearner()
        learner.store.isPremium = true
        #expect([first, second, third].allSatisfy(learner.store.isOpen))
        learner.store.isPremium = false
        #expect(!learner.store.isOpen(third))
    }

    @Test func onlyOneWordOfAFamilyIsAddedADay() throws {
        let learner = try makeLearner()
        try learner.store.add(.test(id: 101))
        #expect(learner.store.reasonNotToAdd(.test(id: 102)) == .familyLimitReached)
        #expect(throws: LearningError.familyLimitReached) {
            try learner.store.add(.test(id: 102))
        }
        #expect(learner.store.reasonNotToAdd(.test(id: 111)) == nil)

        learner.skip(days: 1)
        try learner.store.add(.test(id: 102))
        #expect(learner.store.status(of: .test(id: 102)) == .learning)
    }

    @Test func wordsFromExploreCountTowardsTheDay() throws {
        let learner = try makeLearner()
        try learner.store.add(.test(id: 101))
        #expect(learner.store.newWords.count == 4)
        for _ in 1...4 { try learner.learnNewWord() }
        #expect(learner.store.reasonNotToAdd(.test(id: 111)) == .dailyLimitReached)
    }

    @Test func offeredWordsNeverShareAFamily() throws {
        let family = WordFamily.test(id: 1, wordIDs: [1, 2, 4])
        let learner = try TestLearner(catalog: .test(families: [family]))
        #expect(learner.store.newWords.map(\.id) == [1, 3, 5, 6, 7])
        try learner.learnNewWord()
        #expect(learner.store.newWords.map(\.id) == [3, 5, 6, 7])
        learner.skip(days: 1)
        #expect(learner.store.newWords.first?.id == 2)
    }
}
