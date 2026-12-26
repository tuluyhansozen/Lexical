import Foundation
@testable import LexicalCore

/// A learner whose calendar the test moves forward, with progress on disk.
@MainActor
final class TestLearner {
    private(set) var store: LearningStore
    private var catalog: WordCatalog
    private let url: URL
    private let clock: Clock

    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .gmt
        return calendar
    }()

    init(catalog: WordCatalog = .test(), levelRank: Int? = 10) throws {
        self.catalog = catalog
        url = URL.temporaryStore()
        clock = Clock(Self.calendar.date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 20)) ?? .distantPast)
        store = try Self.open(catalog, url, clock)
        if let levelRank { try store.setLevel(rank: levelRank) }
    }

    var now: Date { clock.now }

    /// Closes the app and opens it again with the same file. An update can
    /// bring a new word list.
    func restart(updatingTo newCatalog: WordCatalog? = nil) throws {
        if let newCatalog { catalog = newCatalog }
        store = try Self.open(catalog, url, clock)
    }

    func skip(days: Int) {
        clock.now = Self.calendar.date(byAdding: .day, value: days, to: clock.now) ?? clock.now
        store.refreshDay()
    }

    func setTime(hour: Int, minute: Int) {
        clock.now = Self.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: clock.now) ?? clock.now
        store.refreshDay()
    }

    /// Adds the next offered word and recalls it until it needs no more practice.
    @discardableResult
    func learnNewWord() throws -> Word {
        guard let word = store.newWords.first else { throw LearningError.dailyLimitReached }
        try store.add(word)
        try practice(word)
        return word
    }

    func practice(_ word: Word) throws {
        while store.needsPractice(word) {
            try store.recordPractice(word, recalled: true)
        }
    }

    func review(_ word: Word, _ rating: Rating, seconds: Double = 8) throws {
        try store.review(word, rating: rating, seconds: seconds)
    }

    private static func open(_ catalog: WordCatalog, _ url: URL, _ clock: Clock) throws -> LearningStore {
        try LearningStore(
            catalog: catalog,
            container: Storage.open(at: url),
            calendar: calendar,
            now: { clock.now }
        )
    }
}

extension URL {
    /// A new place for saved progress, in a folder that doesn't exist yet.
    static func temporaryStore() -> URL {
        .temporaryDirectory.appending(path: UUID().uuidString).appending(path: "Learning.store")
    }
}
