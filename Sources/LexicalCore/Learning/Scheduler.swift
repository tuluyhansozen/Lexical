import Foundation

/// Decides when a word is reviewed next, using the FSRS-4.5 algorithm.
///
/// The formulas match the Open Spaced Repetition reference (py-fsrs 2.2.0).
/// `SchedulerTests` checks them against values that the reference produced.
enum Scheduler {
    /// Reviews are planned for the day the chance of recall falls to this value.
    static let targetRecall = 0.9

    static let weights: [Double] = [
        0.4872, 1.4003, 3.7145, 13.8206,
        5.1618, 1.2298, 0.8975, 0.031,
        1.6474, 0.1367, 1.0461, 2.1072,
        0.0793, 0.3246, 1.587, 0.2272, 2.8755
    ]

    private static let decay = -0.5
    private static let factor = 19.0 / 81.0

    static func firstReview(_ rating: Rating) -> MemoryState {
        MemoryState(
            stability: weights[rating.rawValue - 1],
            difficulty: clampDifficulty(weights[4] - weights[5] * Double(rating.rawValue - 3))
        )
    }

    static func review(_ state: MemoryState, rating: Rating, daysElapsed: Double) -> MemoryState {
        let stability = clampStability(state.stability)
        let difficulty = clampDifficulty(state.difficulty)
        let recall = retrievability(stability: stability, daysElapsed: daysElapsed)
        let nextStability = rating == .again
            ? stabilityAfterForgetting(stability: stability, difficulty: difficulty, recall: recall)
            : stabilityAfterRecall(stability: stability, difficulty: difficulty, recall: recall, rating: rating)
        return MemoryState(
            stability: nextStability,
            difficulty: nextDifficulty(difficulty, rating: rating)
        )
    }

    /// The chance, from 0 to 1, that the learner still recalls the word.
    static func retrievability(stability: Double, daysElapsed: Double) -> Double {
        pow(1 + factor * max(daysElapsed, 0) / clampStability(stability), decay)
    }

    /// Days to wait until the chance of recall falls to `targetRecall`.
    static func interval(stability: Double, targetRecall: Double = Scheduler.targetRecall) -> Double {
        clampStability(stability) / factor * (pow(targetRecall, 1 / decay) - 1)
    }

    private static func stabilityAfterRecall(
        stability: Double,
        difficulty: Double,
        recall: Double,
        rating: Rating
    ) -> Double {
        let hardPenalty = rating == .hard ? weights[15] : 1
        let easyBonus = rating == .easy ? weights[16] : 1
        let growth = exp(weights[8])
            * (11 - difficulty)
            * pow(stability, -weights[9])
            * (exp(weights[10] * (1 - recall)) - 1)
        return clampStability(stability * (1 + growth * hardPenalty * easyBonus))
    }

    private static func stabilityAfterForgetting(stability: Double, difficulty: Double, recall: Double) -> Double {
        clampStability(
            weights[11]
                * pow(difficulty, -weights[12])
                * (pow(stability + 1, weights[13]) - 1)
                * exp(weights[14] * (1 - recall))
        )
    }

    private static func nextDifficulty(_ difficulty: Double, rating: Rating) -> Double {
        let updated = difficulty - weights[6] * Double(rating.rawValue - 3)
        return clampDifficulty(weights[7] * weights[4] + (1 - weights[7]) * updated)
    }

    private static func clampStability(_ value: Double) -> Double {
        min(max(value, 0.01), 36_500)
    }

    private static func clampDifficulty(_ value: Double) -> Double {
        min(max(value, 1), 10)
    }
}
