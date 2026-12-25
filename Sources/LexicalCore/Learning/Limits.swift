/// Every number that decides how much a learner gets or how a word moves on.
/// They are starting values, kept together so that one can change without
/// touching the feature that uses it.
public enum Limits {
    public static let newWordsPerDay = 5

    /// How often a new word must be recalled on the day it is added.
    static let practiceGoal = 2

    /// A word counts as known once it is recalled after at least this many days.
    static let knownGapDays = 30

    /// When a word that was marked as already known comes back for its one check.
    static let alreadyKnownCheckDays = 7

    /// From this gap on, every second review asks the learner to type the word.
    static let typingGapDays = 21

    public static let minutesPerDayChoices = [5, 10, 15, 20, 30]
    public static let defaultMinutesPerDay = 10

    /// Used until the learner has done enough reviews to measure their own pace.
    static let defaultSecondsPerReview = 8.0
    static let reviewsNeededForPace = 20

    /// How far the level moves, in words of the list, when a word turns out easier or harder.
    static let levelStepUp = 10
    static let levelStepDown = 3
}
