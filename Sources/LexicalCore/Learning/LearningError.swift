/// Why a word can't be added today.
public enum LearningError: Error, Equatable {
    case dailyLimitReached
    /// Words from one family are easy to mix up, so only one is added a day.
    case familyLimitReached
}
