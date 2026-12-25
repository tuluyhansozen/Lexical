/// Every number that decides how much a learner gets or how a word moves on.
/// They are starting values, kept together so that one can change without
/// touching the feature that uses it.
public enum Limits {
    static let freeNewWordsPerDay = 5
    public static let premiumNewWordsChoices = [5, 10, 15, 20]
    static let defaultPremiumNewWords = 10

    /// How long one word family stays open to free learners before the next one opens.
    static let freeFamilyDays = 7

    /// How many of the learner's words an article uses. The server accepts no
    /// other numbers.
    static let fewestArticleWords = 5
    static let mostArticleWords = 8

    /// With fewer, articles would soon repeat themselves.
    public static let fewestInterests = 3

    /// The level that articles are written at, by the rank of the words that
    /// the learner is offered.
    static let articleLevels: [(highestRank: Int, level: String)] = [
        (4_500, "B1"), (8_000, "B2"), (14_000, "C1"), (.max, "C2")
    ]

    /// Reviews a day that each new word a day leads to after a year, from a
    /// simulation with the app's scheduler.
    static let reviewsPerDailyNewWord = 7

    /// How often a new word must be recalled on the day it is added.
    static let practiceGoal = 2

    /// A word counts as known once it is recalled after at least this many days.
    static let knownGapDays = 30

    /// When a word that was marked as already known comes back for its one check.
    static let alreadyKnownCheckDays = 7

    /// From this gap on, every second review asks the learner to type the word.
    static let typingGapDays = 21

    public static let minutesPerDayChoices = [5, 10, 15, 20, 30]
    static let defaultMinutesPerDay = 10

    /// Used until the learner has done enough reviews to measure their own pace.
    static let defaultSecondsPerReview = 8.0
    static let reviewsNeededForPace = 20

    /// How far the level moves, in words of the list, when a word turns out easier or harder.
    static let levelStepUp = 10
    static let levelStepDown = 3
}
