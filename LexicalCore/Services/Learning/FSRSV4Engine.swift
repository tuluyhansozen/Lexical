import Foundation

/// FSRS-4.5 scheduler. One internally consistent formula set matching the
/// Open Spaced Repetition reference implementation (py-fsrs 2.2.0, commit
/// 7f5a5d3eb5f0bcf8be5258627a5b698d9652211d); golden vectors in
/// `LexicalCoreTests/Fixtures/fsrs45_golden_vectors.json` pin every branch.
public actor FSRSV4Engine {
    public static let algorithmVersion = "4.5"

    private static let decay = -0.5
    private static let factor = 19.0 / 81.0

    private static let stabilityRange = 0.01...36_500.0
    private static let difficultyRange = 1.0...10.0

    /// Official FSRS-4.5 17-parameter defaults.
    public static let defaultWeights: [Double] = [
        0.4872, 1.4003, 3.7145, 13.8206,
        5.1618, 1.2298, 0.8975, 0.031,
        1.6474, 0.1367, 1.0461, 2.1072,
        0.0793, 0.3246, 1.587, 0.2272, 2.8755
    ]

    public init() {}

    /// Exactly 17 weights are required; any other count falls back to the
    /// defaults wholesale, and non-finite/non-positive entries fall back per
    /// index.
    public nonisolated static func resolvedWeights(_ weights: [Double]?) -> [Double] {
        guard let weights, weights.count == defaultWeights.count else {
            return defaultWeights
        }
        return zip(weights, defaultWeights).map { value, fallback in
            guard value.isFinite, value > 0 else { return fallback }
            return value
        }
    }

    public struct FSRSState: Sendable {
        public let stability: Double
        public let difficulty: Double
        public let retrievability: Double
    }

    /// FSRS-4.5 forgetting curve: R = (1 + 19/81 · t/S)^(-0.5).
    public nonisolated static func retrievability(
        stability: Double,
        elapsedDays: Double
    ) -> Double {
        let stability = max(stability, stabilityRange.lowerBound)
        let elapsed = max(elapsedDays, 0)
        return pow(1 + factor * elapsed / stability, decay)
    }

    public nonisolated static func initialStability(
        rating: FSRSRating,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        return clampStability(max(resolved[rating.rawValue - 1], 0.1))
    }

    public nonisolated static func initialDifficulty(
        rating: FSRSRating,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        return clampDifficulty(resolved[4] - resolved[5] * Double(rating.rawValue - 3))
    }

    public nonisolated static func meanReversion(
        initial: Double,
        current: Double,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        return resolved[7] * initial + (1 - resolved[7]) * current
    }

    public nonisolated static func nextDifficulty(
        difficulty: Double,
        rating: FSRSRating,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        let updated = difficulty - resolved[6] * Double(rating.rawValue - 3)
        return clampDifficulty(
            meanReversion(initial: resolved[4], current: updated, weights: resolved)
        )
    }

    /// Successful review (Hard/Good/Easy). Uses the pre-update difficulty,
    /// matching the reference scheduler.
    public nonisolated static func recallStability(
        stability: Double,
        difficulty: Double,
        retrievability: Double,
        rating: FSRSRating,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        let stability = clampStability(stability)
        let hardPenalty = rating == .hard ? resolved[15] : 1
        let easyBonus = rating == .easy ? resolved[16] : 1
        let growth = exp(resolved[8])
            * (11 - difficulty)
            * pow(stability, -resolved[9])
            * (exp(resolved[10] * (1 - retrievability)) - 1)
        return clampStability(
            stability * (1 + growth * hardPenalty * easyBonus)
        )
    }

    /// Lapse (Again). Uses the pre-update difficulty, matching the reference.
    public nonisolated static func lapseStability(
        stability: Double,
        difficulty: Double,
        retrievability: Double,
        weights: [Double]? = nil
    ) -> Double {
        let resolved = resolvedWeights(weights)
        let stability = clampStability(stability)
        return clampStability(
            resolved[11]
                * pow(difficulty, -resolved[12])
                * (pow(stability + 1, resolved[13]) - 1)
                * exp(resolved[14] * (1 - retrievability))
        )
    }

    public func nextState(
        state: FSRSMemoryState,
        rating: FSRSRating,
        daysElapsed: Double,
        weights: [Double]? = nil
    ) -> FSRSState {
        Self.transition(
            state: state,
            rating: rating,
            daysElapsed: daysElapsed,
            weights: weights
        )
    }

    /// Pure, synchronous transition. Serialized writers use this directly so
    /// their critical sections contain no suspension points.
    public nonisolated static func transition(
        state: FSRSMemoryState,
        rating: FSRSRating,
        daysElapsed: Double,
        weights: [Double]? = nil
    ) -> FSRSState {
        let resolved = Self.resolvedWeights(weights)

        if state.isFirstReview {
            return FSRSState(
                stability: Self.initialStability(rating: rating, weights: resolved),
                difficulty: Self.initialDifficulty(rating: rating, weights: resolved),
                retrievability: 1.0
            )
        }

        let stability = Self.clampStability(state.stability)
        let difficulty = Self.clampDifficulty(state.difficulty)
        let retention = Self.retrievability(
            stability: stability,
            elapsedDays: daysElapsed
        )

        let nextStability: Double
        if rating.isRecall {
            nextStability = Self.recallStability(
                stability: stability,
                difficulty: difficulty,
                retrievability: retention,
                rating: rating,
                weights: resolved
            )
        } else {
            nextStability = Self.lapseStability(
                stability: stability,
                difficulty: difficulty,
                retrievability: retention,
                weights: resolved
            )
        }

        return FSRSState(
            stability: nextStability,
            difficulty: Self.nextDifficulty(
                difficulty: difficulty,
                rating: rating,
                weights: resolved
            ),
            retrievability: retention
        )
    }

    /// Exact inverse of the FSRS-4.5 forgetting curve:
    /// I = S/factor · (r^(1/decay) − 1).
    public func nextInterval(
        stability: Double,
        requestRetention: Double = 0.9
    ) -> Double {
        Self.interval(stability: stability, requestRetention: requestRetention)
    }

    public nonisolated static func interval(
        stability: Double,
        requestRetention: Double = 0.9
    ) -> Double {
        let stability = clampStability(stability)
        let retention = min(max(requestRetention, 0.5), 0.995)
        return stability / factor * (pow(retention, 1 / decay) - 1)
    }

    private nonisolated static func clampStability(_ value: Double) -> Double {
        guard value.isFinite else { return stabilityRange.lowerBound }
        return min(max(value, stabilityRange.lowerBound), stabilityRange.upperBound)
    }

    private nonisolated static func clampDifficulty(_ value: Double) -> Double {
        guard value.isFinite else { return difficultyRange.upperBound }
        return min(max(value, difficultyRange.lowerBound), difficultyRange.upperBound)
    }
}
