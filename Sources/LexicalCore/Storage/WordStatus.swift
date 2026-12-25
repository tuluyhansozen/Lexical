public enum WordStatus: String, CaseIterable, Sendable {
    /// In the daily routine.
    case learning
    /// Recalled after a gap of at least 30 days. Reviews continue.
    case known
    /// Marked by the learner as known before. Checked once, a week later.
    case alreadyKnown
    /// Not wanted. Never offered or reviewed.
    case skipped
}
