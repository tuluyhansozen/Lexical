import Foundation

/// Explicit FSRS grade semantics. Hard is a recalled card for the FSRS math;
/// only Good/Easy satisfy the app's session-graduation rule.
public enum FSRSRating: Int, CaseIterable, Sendable, Codable {
    case again = 1, hard, good, easy

    public var isRecall: Bool { self != .again }
    public var graduatesSession: Bool { rawValue >= 3 }
}

/// The memory state a transition starts from. `reviewCount == 0` selects the
/// initial-stability/difficulty path instead of the established-card update.
public struct FSRSMemoryState: Sendable, Equatable {
    public let stability: Double
    public let difficulty: Double
    public let reviewCount: Int

    public var isFirstReview: Bool { reviewCount == 0 }

    public init(stability: Double, difficulty: Double, reviewCount: Int) {
        self.stability = stability
        self.difficulty = difficulty
        self.reviewCount = reviewCount
    }
}
