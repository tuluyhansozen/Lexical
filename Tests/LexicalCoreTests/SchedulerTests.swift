import Foundation
import Testing
@testable import LexicalCore

/// Checks the scheduler against values computed by the reference, py-fsrs 2.2.0.
struct SchedulerTests {
    private let reference: Reference

    init() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "fsrs45_golden_vectors.json")
        reference = try JSONDecoder().decode(Reference.self, from: Data(contentsOf: url))
    }

    @Test func usesTheReferenceWeights() {
        #expect(Scheduler.weights == reference.weights)
    }

    @Test func firstReviewMatchesReference() throws {
        for expected in reference.initial {
            let state = Scheduler.firstReview(try #require(Rating(rawValue: expected.grade)))
            #expect(isClose(state.stability, expected.stability))
            #expect(isClose(state.difficulty, expected.difficulty))
        }
    }

    @Test func retrievabilityMatchesReference() {
        for expected in reference.retrievability {
            let recall = Scheduler.retrievability(
                stability: expected.stability,
                daysElapsed: expected.elapsedDays
            )
            #expect(isClose(recall, expected.expected))
        }
    }

    @Test func intervalMatchesReference() {
        for expected in reference.intervals {
            let days = Scheduler.interval(
                stability: expected.stability,
                targetRecall: expected.requestRetention
            )
            #expect(isClose(days, expected.expected))
        }
    }

    @Test func laterReviewsMatchReference() throws {
        #expect(!reference.transitions.isEmpty)
        for expected in reference.transitions {
            let next = Scheduler.review(
                MemoryState(stability: expected.stability, difficulty: expected.difficulty),
                rating: try #require(Rating(rawValue: expected.grade)),
                daysElapsed: expected.elapsedDays
            )
            #expect(isClose(next.stability, expected.expectedStability))
            #expect(isClose(next.difficulty, expected.expectedDifficulty))
        }
    }

    private func isClose(_ value: Double, _ expected: Double) -> Bool {
        abs(value - expected) < 1e-9
    }
}

private struct Reference: Decodable {
    struct Initial: Decodable {
        let grade: Int
        let stability, difficulty: Double
    }

    struct Retrievability: Decodable {
        let stability, elapsedDays, expected: Double
    }

    struct Interval: Decodable {
        let stability, requestRetention, expected: Double
    }

    struct Transition: Decodable {
        let grade: Int
        let stability, difficulty, elapsedDays, expectedStability, expectedDifficulty: Double
    }

    let weights: [Double]
    let initial: [Initial]
    let retrievability: [Retrievability]
    let intervals: [Interval]
    let transitions: [Transition]
}
