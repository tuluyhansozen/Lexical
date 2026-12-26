import Foundation
import Observation
import SwiftData

/// Everything the learner can do, in one place. Every screen uses these
/// actions, and no other code changes the learner's progress.
@MainActor
@Observable
public final class LearningStore {
    public let catalog: WordCatalog
    /// Start of the day that "due" and "today" refer to.
    public private(set) var today: Date
    /// Whether the learner has a subscription. Apple keeps the record of that,
    /// so it is never saved with the progress.
    public var isPremium = false

    var profile: LearnerProfile?
    /// Only words that are in the catalog. See `load()`.
    var entries: [Int: WordEntry] = [:]
    var reviews: [ReviewRecord] = []
    /// Newest first, like `articles`.
    var savedArticles: [SavedArticle] = []
    public internal(set) var articles: [Article] = []

    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored let now: () -> Date

    public init(
        catalog: WordCatalog,
        container: ModelContainer,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { .now }
    ) throws {
        self.catalog = catalog
        self.calendar = calendar
        self.now = now
        today = calendar.startOfDay(for: now())
        context = ModelContext(container)
        context.autosaveEnabled = false
        try load()
    }

    /// Call when the app becomes active, because the day may have changed.
    public func refreshDay() {
        let currentDay = calendar.startOfDay(for: now())
        if currentDay != today { today = currentDay }
    }

    // MARK: - Learner

    public func setLevel(rank: Int) throws {
        try save {
            if let profile {
                profile.levelRank = rank
            } else {
                let profile = LearnerProfile(
                    levelRank: rank,
                    minutesPerDay: Limits.defaultMinutesPerDay,
                    createdAt: now()
                )
                context.insert(profile)
                self.profile = profile
            }
        }
    }

    public func setMinutesPerDay(_ minutes: Int) throws {
        try save { profile?.minutesPerDay = minutes }
    }

    public func setNewWordsPerDay(_ count: Int) throws {
        try save { profile?.newWordsPerDay = count }
    }

    /// Minutes after midnight, or nil to turn the reminder off.
    public func setReminder(minute: Int?) throws {
        try save { profile?.reminderMinute = minute }
    }

    public func setInterests(_ interests: Set<Interest>) throws {
        try save { profile?.interestValues = interests.map(\.rawValue).sorted() }
    }

    public func deleteAllData() throws {
        // Includes the words that are no longer in the catalog.
        let savedEntries = try context.fetch(FetchDescriptor<WordEntry>())
        try save {
            savedEntries.forEach(context.delete)
            reviews.forEach(context.delete)
            savedArticles.forEach(context.delete)
            if let profile { context.delete(profile) }
            entries = [:]
            reviews = []
            savedArticles = []
            articles = []
            profile = nil
        }
    }

    // MARK: - Choosing words

    /// Adds a word to the learning list. It is practised today and first
    /// reviewed tomorrow.
    public func add(_ word: Word) throws {
        if entries[word.id]?.status.isAdded == true { return }
        if let reason = reasonNotToAdd(word) { throw reason }
        try save {
            let entry = entry(for: word, status: .learning)
            entry.addedAt = now()
            entry.practiceCount = 0
            entry.reviewCount = 0
            entry.memory = nil
            entry.lastReviewedAt = nil
            entry.dueAt = nil
        }
    }

    /// Keeps the word out of the routine, except for one check a week later.
    public func markAlreadyKnown(_ word: Word) throws {
        try save {
            let entry = entry(for: word, status: .alreadyKnown)
            entry.lastReviewedAt = now()
            entry.dueAt = day(after: Limits.alreadyKnownCheckDays)
            moveLevel(by: Limits.levelStepUp)
        }
    }

    /// Used both to turn down an offered word and to remove one from the list.
    public func skip(_ word: Word) throws {
        try save {
            entry(for: word, status: .skipped).dueAt = nil
        }
    }

    // MARK: - Practice and reviews

    /// Records one try on the day a word is added. The first try decides how
    /// soon later reviews come. Recalling it often enough plans the first review.
    public func recordPractice(_ word: Word, recalled: Bool) throws {
        guard let entry = entries[word.id], entry.needsPractice else { return }
        try save {
            if entry.memory == nil {
                entry.memory = Scheduler.firstReview(recalled ? .good : .again)
            }
            entry.lastReviewedAt = now()
            if recalled { entry.practiceCount += 1 }
            if entry.practiceCount >= Limits.practiceGoal { entry.dueAt = day(after: 1) }
        }
    }

    /// Records an answer and plans the next review. Only the first answer of
    /// the day counts, so repeating a forgotten word does not change the plan.
    public func review(_ word: Word, rating: Rating, seconds: Double) throws {
        guard let entry = entries[word.id], isDue(entry) else { return }
        try record(rating, for: entry, seconds: seconds)
    }

    /// Records an answer from the recall check after an article. It counts as a
    /// review even if the word is not due yet, but only once a day.
    public func reviewAfterReading(_ word: Word, rating: Rating, seconds: Double) throws {
        guard countsAfterReading(word), let entry = entries[word.id] else { return }
        try record(rating, for: entry, seconds: seconds)
    }

    private func record(_ rating: Rating, for entry: WordEntry, seconds: Double) throws {
        let gapDays = gapDays(of: entry)
        try save {
            if entry.status == .alreadyKnown, rating != .again {
                // The one check is passed.
                entry.dueAt = nil
            } else {
                let memory = nextMemory(of: entry, rating: rating)
                entry.memory = memory
                entry.dueAt = day(after: Self.daysUntilReview(memory))
                if rating == .again {
                    entry.status = .learning
                } else if gapDays >= Limits.knownGapDays {
                    entry.status = .known
                }
            }
            entry.reviewCount += 1
            entry.lastReviewedAt = now()
            if rating == .again { moveLevel(by: -Limits.levelStepDown) }

            let record = ReviewRecord(
                wordID: entry.wordID,
                rating: rating,
                reviewedAt: now(),
                gapDays: gapDays,
                seconds: seconds
            )
            context.insert(record)
            reviews.append(record)
        }
    }

    /// Days until the word comes back, shown on the rating buttons.
    /// Nil if the word would not come back.
    public func daysUntilReview(of word: Word, rating: Rating) -> Int? {
        guard let entry = entries[word.id] else { return nil }
        if entry.status == .alreadyKnown, rating != .again { return nil }
        return Self.daysUntilReview(nextMemory(of: entry, rating: rating))
    }

    // MARK: - Internals

    func isDue(_ entry: WordEntry) -> Bool {
        guard let dueAt = entry.dueAt else { return false }
        return dueAt < day(after: 1)
    }

    func day(after days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: today) ?? today
    }

    /// Calendar days from the day of `start` to `end`.
    func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: end).day ?? 0
    }

    func gapDays(of entry: WordEntry) -> Int {
        guard let lastReviewedAt = entry.lastReviewedAt else { return 0 }
        return max(0, days(from: lastReviewedAt, to: today))
    }

    private static func daysUntilReview(_ memory: MemoryState) -> Int {
        max(1, Int(Scheduler.interval(stability: memory.stability).rounded()))
    }

    private func nextMemory(of entry: WordEntry, rating: Rating) -> MemoryState {
        guard let memory = entry.memory else { return Scheduler.firstReview(rating) }
        return Scheduler.review(memory, rating: rating, daysElapsed: Double(gapDays(of: entry)))
    }

    private func moveLevel(by steps: Int) {
        guard let profile else { return }
        profile.levelRank = catalog.rank(from: profile.levelRank, movedBy: steps)
    }

    private func entry(for word: Word, status: WordStatus) -> WordEntry {
        if let entry = entries[word.id] {
            entry.status = status
            return entry
        }
        let entry = WordEntry(wordID: word.id, status: status)
        context.insert(entry)
        entries[word.id] = entry
        return entry
    }

    /// Applies a change and writes it to disk. If writing fails, the change is undone.
    func save(_ change: () -> Void) throws {
        change()
        do {
            try context.save()
        } catch {
            context.rollback()
            try load()
            throw error
        }
    }

    /// A word that an update took out of the catalog can't be shown, so it must
    /// not count as due either. Its progress stays saved in case it returns.
    private func load() throws {
        profile = try context.fetch(FetchDescriptor<LearnerProfile>()).first
        entries = try Dictionary(
            context.fetch(FetchDescriptor<WordEntry>())
                .filter { catalog[$0.wordID] != nil }
                .map { ($0.wordID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        reviews = try context.fetch(FetchDescriptor<ReviewRecord>(sortBy: [SortDescriptor(\.reviewedAt)]))
        savedArticles = try context.fetch(
            FetchDescriptor<SavedArticle>(sortBy: [SortDescriptor(\.receivedAt, order: .reverse)])
        )
        articles = try savedArticles.map { try JSONDecoder().decode(Article.self, from: $0.content) }
    }
}
