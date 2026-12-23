import Foundation
import LexicalCore
import XCTest

private struct Fixture: Decodable {
    struct Initial: Decodable {
        let grade: Int
        let stability: Double
        let difficulty: Double
    }

    struct Retrievability: Decodable {
        let stability: Double
        let elapsedDays: Double
        let expected: Double
    }

    struct Interval: Decodable {
        let stability: Double
        let requestRetention: Double
        let expected: Double
    }

    struct Transition: Decodable {
        let stability: Double
        let difficulty: Double
        let elapsedDays: Double
        let grade: Int
        let expectedRetrievability: Double
        let expectedStability: Double
        let expectedDifficulty: Double
    }

    let weights: [Double]
    let initial: [Initial]
    let retrievability: [Retrievability]
    let intervals: [Interval]
    let transitions: [Transition]
}

/// Golden vectors generated from the Open Spaced Repetition py-fsrs 2.2.0
/// reference implementation (FSRS-4.5); see the fixture's `upstream` block.
/// Expected values are never computed with production methods.
final class FSRSV4EngineGoldenTests: XCTestCase {

    private static let accuracy = 1e-9

    private struct Extreme {
        let stability: Double
        let difficulty: Double
        let elapsed: Double
        let rating: FSRSRating
    }

    private func loadFixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/fsrs45_golden_vectors.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Fixture.self, from: data)
    }

    func testDefaultWeightsAreTheOfficialFSRS45Parameters() throws {
        let fixture = try loadFixture()
        XCTAssertEqual(FSRSV4Engine.defaultWeights.count, 17)
        XCTAssertEqual(FSRSV4Engine.defaultWeights, fixture.weights)
        XCTAssertEqual(FSRSV4Engine.algorithmVersion, "4.5")
    }

    func testInitialStabilityUsesFirstFourWeights() throws {
        let fixture = try loadFixture()
        for vector in fixture.initial {
            let rating = try XCTUnwrap(FSRSRating(rawValue: vector.grade))
            XCTAssertEqual(
                FSRSV4Engine.initialStability(rating: rating, weights: fixture.weights),
                vector.stability,
                accuracy: Self.accuracy
            )
        }
    }

    func testInitialDifficultyMatchesReference() throws {
        let fixture = try loadFixture()
        for vector in fixture.initial {
            let rating = try XCTUnwrap(FSRSRating(rawValue: vector.grade))
            XCTAssertEqual(
                FSRSV4Engine.initialDifficulty(rating: rating, weights: fixture.weights),
                vector.difficulty,
                accuracy: Self.accuracy
            )
        }
    }

    func testRetrievabilityGoldenValues() throws {
        let fixture = try loadFixture()
        for vector in fixture.retrievability {
            XCTAssertEqual(
                FSRSV4Engine.retrievability(
                    stability: vector.stability,
                    elapsedDays: vector.elapsedDays
                ),
                vector.expected,
                accuracy: Self.accuracy
            )
        }
        // Anchors named by the remediation plan.
        XCTAssertEqual(
            FSRSV4Engine.retrievability(stability: 10, elapsedDays: 10),
            0.9,
            accuracy: Self.accuracy
        )
        XCTAssertEqual(
            FSRSV4Engine.retrievability(stability: 10, elapsedDays: 1),
            0.9884739856,
            accuracy: 1e-9
        )
        XCTAssertEqual(
            FSRSV4Engine.retrievability(stability: 10, elapsedDays: 30),
            0.7661308777,
            accuracy: 1e-9
        )
    }

    func testNextIntervalGoldenValues() async throws {
        let fixture = try loadFixture()
        let engine = FSRSV4Engine()
        for vector in fixture.intervals {
            let interval = await engine.nextInterval(
                stability: vector.stability,
                requestRetention: vector.requestRetention
            )
            XCTAssertEqual(interval, vector.expected, accuracy: Self.accuracy)
        }
        let planAnchor = await engine.nextInterval(
            stability: 10, requestRetention: 0.8
        )
        XCTAssertEqual(planAnchor, 23.9802631579, accuracy: 1e-9)
    }

    func testEstablishedTransitionsMatchReference() async throws {
        let fixture = try loadFixture()
        let engine = FSRSV4Engine()
        for vector in fixture.transitions {
            let rating = try XCTUnwrap(FSRSRating(rawValue: vector.grade))
            let state = FSRSMemoryState(
                stability: vector.stability,
                difficulty: vector.difficulty,
                reviewCount: 3
            )
            let next = await engine.nextState(
                state: state,
                rating: rating,
                daysElapsed: vector.elapsedDays,
                weights: fixture.weights
            )
            XCTAssertEqual(
                next.retrievability,
                vector.expectedRetrievability,
                accuracy: Self.accuracy,
                "retrievability for \(vector)"
            )
            XCTAssertEqual(
                next.stability,
                vector.expectedStability,
                accuracy: Self.accuracy,
                "stability for \(vector)"
            )
            XCTAssertEqual(
                next.difficulty,
                vector.expectedDifficulty,
                accuracy: Self.accuracy,
                "difficulty for \(vector)"
            )
        }
    }

    func testHardIsARecallWithHardPenalty() throws {
        let fixture = try loadFixture()
        let hard = FSRSV4Engine.recallStability(
            stability: 10,
            difficulty: 5,
            retrievability: 0.9,
            rating: .hard,
            weights: fixture.weights
        )
        let good = FSRSV4Engine.recallStability(
            stability: 10,
            difficulty: 5,
            retrievability: 0.9,
            rating: .good,
            weights: fixture.weights
        )
        let easy = FSRSV4Engine.recallStability(
            stability: 10,
            difficulty: 5,
            retrievability: 0.9,
            rating: .easy,
            weights: fixture.weights
        )
        XCTAssertTrue(FSRSRating.hard.isRecall)
        XCTAssertFalse(FSRSRating.again.isRecall)
        XCTAssertGreaterThan(hard, 10, "hard is still a recall: stability grows")
        XCTAssertLessThan(hard, good, "w15 hard penalty slows growth")
        XCTAssertGreaterThan(easy, good, "w16 easy bonus accelerates growth")
    }

    func testLapseUsesTheForgetFormula() throws {
        let fixture = try loadFixture()
        let vector = try XCTUnwrap(
            fixture.transitions.first { $0.grade == 1 && $0.stability == 10.0 }
        )
        XCTAssertEqual(
            FSRSV4Engine.lapseStability(
                stability: vector.stability,
                difficulty: vector.difficulty,
                retrievability: vector.expectedRetrievability,
                weights: fixture.weights
            ),
            vector.expectedStability,
            accuracy: Self.accuracy
        )
        XCTAssertLessThan(vector.expectedStability, vector.stability)
    }

    func testSessionGraduationSemantics() {
        XCTAssertFalse(FSRSRating.again.graduatesSession)
        XCTAssertFalse(FSRSRating.hard.graduatesSession)
        XCTAssertTrue(FSRSRating.good.graduatesSession)
        XCTAssertTrue(FSRSRating.easy.graduatesSession)
    }

    func testInvalidWeightsFallBackPerIndex() {
        var weights = FSRSV4Engine.defaultWeights
        weights[3] = .nan
        weights[8] = -1
        let resolved = FSRSV4Engine.resolvedWeights(weights)
        XCTAssertEqual(resolved[3], FSRSV4Engine.defaultWeights[3])
        XCTAssertEqual(resolved[8], FSRSV4Engine.defaultWeights[8])
        XCTAssertEqual(resolved[0], weights[0])
    }

    func testWrongWeightCountFallsBackToDefaults() {
        XCTAssertEqual(
            FSRSV4Engine.resolvedWeights([1.0, 2.0]),
            FSRSV4Engine.defaultWeights
        )
        XCTAssertEqual(
            FSRSV4Engine.resolvedWeights(nil),
            FSRSV4Engine.defaultWeights
        )
        XCTAssertEqual(
            FSRSV4Engine.resolvedWeights(
                FSRSV4Engine.defaultWeights + [1.0]
            ),
            FSRSV4Engine.defaultWeights
        )
    }

    func testFirstReviewUsesInitialStabilityAndDifficulty() async throws {
        let fixture = try loadFixture()
        let engine = FSRSV4Engine()
        for vector in fixture.initial {
            let rating = try XCTUnwrap(FSRSRating(rawValue: vector.grade))
            let next = await engine.nextState(
                state: FSRSMemoryState(
                    stability: 0,
                    difficulty: 0,
                    reviewCount: 0
                ),
                rating: rating,
                daysElapsed: 0,
                weights: fixture.weights
            )
            XCTAssertEqual(next.stability, vector.stability, accuracy: Self.accuracy)
            XCTAssertEqual(next.difficulty, vector.difficulty, accuracy: Self.accuracy)
        }
    }

    func testOutputsAreFiniteAndClamped() async {
        let engine = FSRSV4Engine()
        let extremes: [Extreme] = [
            .init(stability: 1e12, difficulty: 12, elapsed: 1e9, rating: .easy),
            .init(stability: 1e-12, difficulty: -5, elapsed: 0, rating: .again),
            .init(stability: 36_500, difficulty: 1, elapsed: 36_500, rating: .good),
            .init(stability: 0, difficulty: 0, elapsed: -10, rating: .hard)
        ]
        for sample in extremes {
            let next = await engine.nextState(
                state: FSRSMemoryState(
                    stability: sample.stability,
                    difficulty: sample.difficulty,
                    reviewCount: 5
                ),
                rating: sample.rating,
                daysElapsed: sample.elapsed
            )
            XCTAssertTrue(next.stability.isFinite)
            XCTAssertTrue(next.difficulty.isFinite)
            XCTAssertTrue(next.retrievability.isFinite)
            XCTAssertTrue((0.01...36_500).contains(next.stability))
            XCTAssertTrue((1.0...10.0).contains(next.difficulty))
            XCTAssertTrue((0.0...1.0).contains(next.retrievability))
        }
    }
}
