import Foundation

/// What is left to do today.
extension LearningStore {
    /// False until the level check is done.
    public var hasLearner: Bool { profile != nil }

    /// The reviews for today. If more are due than fit the learner's daily
    /// time, the words most likely to be forgotten come first and the rest
    /// wait a day. This also spreads the work after missed days.
    public var todaysReviews: [Word] {
        let capacity = max(0, reviewsPerDay - reviewsDoneToday)
        return dueEntries
            .map { (entry: $0, recall: chanceOfRecall($0)) }
            .sorted { ($0.recall, $0.entry.wordID) < ($1.recall, $1.entry.wordID) }
            .prefix(capacity)
            .compactMap { catalog[$0.entry.wordID] }
    }

    /// New words to offer now. Empty when the day's limit is reached or when
    /// reviews already fill the learner's daily time.
    public var newWords: [Word] {
        guard let profile, !areNewWordsPaused else { return [] }
        return catalog.suggestions(
            from: profile.levelRank,
            excluding: Set(entries.keys),
            usedFamilies: familiesAddedToToday,
            limit: newWordsLeft
        )
    }

    /// A few words that a learner at this rank would start with.
    public func previewWords(from rank: Int) -> [Word] {
        catalog.suggestions(from: rank, excluding: Set(entries.keys), limit: 3)
    }

    /// The learner's choice only counts while they have Premium.
    public var newWordsPerDay: Int {
        guard isPremium else { return Limits.freeNewWordsPerDay }
        return profile?.newWordsPerDay ?? Limits.defaultPremiumNewWords
    }

    public var newWordsLeft: Int {
        max(0, newWordsPerDay - newWordsAddedToday)
    }

    public var newWordsAddedToday: Int {
        entriesAddedToday.count
    }

    /// Nil if the word can be added now.
    public func reasonNotToAdd(_ word: Word) -> LearningError? {
        if newWordsLeft == 0 { return .dailyLimitReached }
        if let family = catalog.family(of: word), familiesAddedToToday.contains(family) {
            return .familyLimitReached
        }
        return nil
    }

    public var areNewWordsPaused: Bool {
        dueEntries.count + reviewsDoneToday >= reviewsPerDay
    }

    /// Added words that still have to be recalled before their first review.
    public var wordsToPractice: [Word] {
        entries.values.filter(\.needsPractice)
            .sorted { $0.wordID < $1.wordID }
            .compactMap { catalog[$0.wordID] }
    }

    /// False once the word was reviewed today, even if it is repeated because
    /// the learner forgot it.
    public func isDue(_ word: Word) -> Bool {
        entries[word.id].map(isDue) ?? false
    }

    public func needsPractice(_ word: Word) -> Bool {
        entries[word.id]?.needsPractice ?? false
    }

    /// Whether this review shows the meaning and asks for the word.
    public func asksForTyping(_ word: Word) -> Bool {
        guard let entry = entries[word.id], entry.status != .alreadyKnown,
              let dueAt = entry.dueAt, let lastReviewedAt = entry.lastReviewedAt
        else { return false }
        return days(from: lastReviewedAt, to: dueAt) >= Limits.typingGapDays && entry.reviewCount.isMultiple(of: 2)
    }

    /// The example to show with a card. The examples take turns, so that the
    /// learner remembers the word and not one sentence.
    public func example(for word: Word) -> Example? {
        guard let entry = entries[word.id], !word.examples.isEmpty else { return word.examples.first }
        // Every second review is typed. The turn shifts after each pair of
        // reviews, or typing would always come with the same example.
        let turn = entry.needsPractice ? entry.practiceCount : entry.reviewCount + entry.reviewCount / 2
        return word.examples[turn % word.examples.count]
    }

    public var minutesPerDay: Int {
        profile?.minutesPerDay ?? Limits.defaultMinutesPerDay
    }

    public var reminderMinute: Int? {
        profile?.reminderMinute
    }

    /// Whether there is anything left to do today.
    public var hasWorkToday: Bool {
        !todaysReviews.isEmpty || !wordsToPractice.isEmpty || !newWords.isEmpty
    }

    /// Minutes of reviews a day that a number of new words a day leads to
    /// after a year, at the learner's own pace.
    public func reviewMinutes(forNewWordsPerDay count: Int) -> Int {
        let reviews = Double(count * Limits.reviewsPerDailyNewWord)
        return Int((reviews * secondsPerReview / 60).rounded(.up))
    }

    var levelRank: Int? { profile?.levelRank }

    var reviewsPerDay: Int {
        Int(Double(minutesPerDay) * 60 / secondsPerReview)
    }

    private var entriesAddedToday: [WordEntry] {
        let tomorrow = day(after: 1)
        return entries.values.filter { entry in
            entry.addedAt.map { $0 >= today && $0 < tomorrow } ?? false
        }
    }

    private var familiesAddedToToday: Set<WordFamily> {
        Set(entriesAddedToday.compactMap { catalog[$0.wordID].flatMap(catalog.family(of:)) })
    }

    private var reviewsDoneToday: Int {
        reviews.reversed().prefix { $0.reviewedAt >= today }.count
    }

    private var dueEntries: [WordEntry] {
        let tomorrow = day(after: 1)
        return entries.values.filter { entry in
            entry.dueAt.map { $0 < tomorrow } ?? false
        }
    }

    /// The learner's own pace over their latest reviews. A long pause counts
    /// as a minute at most, because the learner probably put the phone down.
    private var secondsPerReview: Double {
        let latest = reviews.suffix(100)
        guard latest.count >= Limits.reviewsNeededForPace else { return Limits.defaultSecondsPerReview }
        let total = latest.reduce(0) { $0 + min($1.seconds, 60) }
        return max(3, total / Double(latest.count))
    }

    private func chanceOfRecall(_ entry: WordEntry) -> Double {
        guard let memory = entry.memory else { return Scheduler.targetRecall }
        return Scheduler.retrievability(
            stability: memory.stability,
            daysElapsed: Double(gapDays(of: entry))
        )
    }
}
