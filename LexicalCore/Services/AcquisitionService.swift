import Foundation
import SwiftData

/// A lemma is acquired at its first explicit Good/Easy review (product
/// decision 8). Stats, the library, and the widget all count this way.
public struct Acquisition: Equatable, Sendable {
    public let lemma: String
    public let acquiredAt: Date

    public init(lemma: String, acquiredAt: Date) {
        self.lemma = lemma
        self.acquiredAt = acquiredAt
    }
}

public struct AcquisitionService: Sendable {
    public init() {}

    /// Hard, Again, session attempts, implicit exposure, ignored words, and
    /// duplicate sync events never create an acquisition.
    public static func acquisitions(from events: [ReviewEvent], ignoredLemmas: Set<String>) -> [Acquisition] {
        var seenEventIds = Set<String>()
        var firstByLemma: [String: Date] = [:]
        for event in events.sorted(by: { ($0.reviewDate, $0.eventId) < ($1.reviewDate, $1.eventId) }) {
            guard seenEventIds.insert(event.eventId).inserted else { continue }
            guard qualifies(event), !ignoredLemmas.contains(event.lemma), firstByLemma[event.lemma] == nil else { continue }
            firstByLemma[event.lemma] = event.reviewDate
        }
        return firstByLemma
            .map { Acquisition(lemma: $0.key, acquiredAt: $0.value) }
            .sorted { ($0.acquiredAt, $0.lemma) < ($1.acquiredAt, $1.lemma) }
    }

    public static func qualifies(_ event: ReviewEvent) -> Bool {
        ReviewEvent.isExplicitReviewState(event.reviewState) && (FSRSRating(rawValue: event.grade)?.graduatesSession ?? false)
    }

    public func acquisitions(userId: String, modelContext: ModelContext) throws -> [Acquisition] {
        let events = try modelContext.fetch(FetchDescriptor<ReviewEvent>(predicate: #Predicate { $0.userId == userId }))
        let profile = try modelContext.fetch(FetchDescriptor<UserProfile>(predicate: #Predicate { $0.userId == userId })).first
        let ignored = Set((profile?.ignoredWords ?? []).map { $0.lowercased() })
        return Self.acquisitions(from: events, ignoredLemmas: ignored)
    }
}

public struct AcquisitionSummary: Equatable, Sendable {
    public let count: Int
    public let latestAcquiredAt: Date?

    public init(count: Int, latestAcquiredAt: Date?) {
        self.count = count
        self.latestAcquiredAt = latestAcquiredAt
    }
}

/// O(1) aggregate in app-group defaults for the widget and other readers
/// that must not scan `ReviewEvent`. The write path notes each first
/// acquisition; launch and sync repair it from `AcquisitionService`.
/// `@unchecked Sendable`: its only stored state is `UserDefaults`, which is thread-safe.
public struct AcquisitionSummaryCache: @unchecked Sendable {
    public static let shared = AcquisitionSummaryCache(defaults: AppPreferences.sharedDefaults)

    private static let countKey = "lexical.acquisition.count.v1"
    private static let watermarkKey = "lexical.acquisition.watermark.v1"
    private static let userKey = "lexical.acquisition.user.v1"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func read(userId: String) -> AcquisitionSummary? {
        guard defaults.string(forKey: Self.userKey) == userId else { return nil }
        let watermark = defaults.object(forKey: Self.watermarkKey) as? Double
        return AcquisitionSummary(
            count: defaults.integer(forKey: Self.countKey),
            latestAcquiredAt: watermark.map(Date.init(timeIntervalSince1970:))
        )
    }

    public func write(userId: String, acquisitions: [Acquisition]) {
        store(userId: userId, count: acquisitions.count, latest: acquisitions.map(\.acquiredAt).max())
    }

    public func noteAcquisition(userId: String, at date: Date) {
        let current = read(userId: userId) ?? AcquisitionSummary(count: 0, latestAcquiredAt: nil)
        store(userId: userId, count: current.count + 1, latest: max(current.latestAcquiredAt ?? .distantPast, date))
    }

    @discardableResult
    public func repair(userId: String, modelContext: ModelContext) throws -> AcquisitionSummary {
        let acquisitions = try AcquisitionService().acquisitions(userId: userId, modelContext: modelContext)
        write(userId: userId, acquisitions: acquisitions)
        return AcquisitionSummary(count: acquisitions.count, latestAcquiredAt: acquisitions.map(\.acquiredAt).max())
    }

    private func store(userId: String, count: Int, latest: Date?) {
        defaults.set(userId, forKey: Self.userKey)
        defaults.set(count, forKey: Self.countKey)
        if let latest {
            defaults.set(latest.timeIntervalSince1970, forKey: Self.watermarkKey)
        } else {
            defaults.removeObject(forKey: Self.watermarkKey)
        }
    }
}
