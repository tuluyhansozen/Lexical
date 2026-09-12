import Foundation
import SwiftData
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Shared widget identifiers. The widget declaration, reload calls, and tests
/// must all use this constant so a string mismatch cannot silently block
/// timeline reloads.
public enum WidgetConstants {
    public static let microDoseKind = "MicroDoseWidget"
}

public struct WidgetDueCard: Codable, Equatable, Sendable {
    public let lemma: String
    public let definition: String

    public init(lemma: String, definition: String) {
        self.lemma = lemma
        self.definition = definition
    }
}

public struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// Upper bound on cards carried to extensions; `dueCount` is the true total.
    public static let maxDueCards = 10

    /// Most overdue first. Intents and the widget grade only lemmas listed here.
    public let dueCards: [WidgetDueCard]
    public let dueCount: Int
    public let learnedCount: Int
    public let dailyGoal: Int
    public let generatedAt: Date

    public var dueCard: WidgetDueCard? { dueCards.first }

    public init(
        dueCards: [WidgetDueCard],
        dueCount: Int,
        learnedCount: Int,
        dailyGoal: Int,
        generatedAt: Date
    ) {
        self.dueCards = Array(dueCards.prefix(Self.maxDueCards))
        self.dueCount = max(dueCount, self.dueCards.count)
        self.learnedCount = learnedCount
        self.dailyGoal = dailyGoal
        self.generatedAt = generatedAt
    }

    public init(
        dueCard: WidgetDueCard?,
        learnedCount: Int,
        dailyGoal: Int,
        generatedAt: Date
    ) {
        self.init(
            dueCards: dueCard.map { [$0] } ?? [],
            dueCount: dueCard == nil ? 0 : 1,
            learnedCount: learnedCount,
            dailyGoal: dailyGoal,
            generatedAt: generatedAt
        )
    }

    private enum CodingKeys: String, CodingKey {
        case dueCards, dueCount, learnedCount, dailyGoal, generatedAt
        case dueCard // v1 files written before the list existed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let cards = try container.decodeIfPresent([WidgetDueCard].self, forKey: .dueCards)
            ?? container.decodeIfPresent(WidgetDueCard.self, forKey: .dueCard).map { [$0] }
            ?? []
        self.init(
            dueCards: cards,
            dueCount: try container.decodeIfPresent(Int.self, forKey: .dueCount) ?? cards.count,
            learnedCount: try container.decode(Int.self, forKey: .learnedCount),
            dailyGoal: try container.decode(Int.self, forKey: .dailyGoal),
            generatedAt: try container.decode(Date.self, forKey: .generatedAt)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(dueCards, forKey: .dueCards)
        try container.encode(dueCount, forKey: .dueCount)
        try container.encode(learnedCount, forKey: .learnedCount)
        try container.encode(dailyGoal, forKey: .dailyGoal)
        try container.encode(generatedAt, forKey: .generatedAt)
    }
}

/// Computes the widget snapshot inside the app process. The widget extension
/// never opens the SwiftData store; it only reads the snapshot file written
/// through `WidgetSnapshotStore`.
@MainActor
public enum WidgetSnapshotService {
    public nonisolated static let dailyGoalKey = "dailyGoal"
    public nonisolated static let fallbackDailyGoal = 5

    public static func makeSnapshot(
        modelContext: ModelContext,
        defaults: UserDefaults,
        now: Date = Date()
    ) throws -> WidgetSnapshot {
        let activeUserId = defaults.string(
            forKey: UserProfile.activeUserDefaultsKey
        ) ?? UserProfile.fallbackLocalUserID

        let states = try modelContext
            .fetch(FetchDescriptor<UserWordState>())
            .filter { $0.userId == activeUserId && $0.status != .ignored }

        let dueStates = states
            .filter { state in
                guard let nextReviewDate = state.nextReviewDate else { return false }
                return nextReviewDate <= now
            }
            .sorted { ($0.nextReviewDate ?? now, $0.lemma) < ($1.nextReviewDate ?? now, $1.lemma) }
        let dueLemmas = dueStates.prefix(WidgetSnapshot.maxDueCards).map(\.lemma)
        let definitions = try modelContext.fetch(
            FetchDescriptor<LexemeDefinition>(predicate: #Predicate { dueLemmas.contains($0.lemma) })
        )
        let dueCards = dueLemmas.map { lemma in
            WidgetDueCard(
                lemma: lemma,
                definition: definitions.first { $0.lemma == lemma }?.basicMeaning ?? "Tap to review this card."
            )
        }

        let learnedCount = states
            .filter { $0.reviewCount > 0 || $0.status == .known }
            .count

        return WidgetSnapshot(
            dueCards: dueCards,
            dueCount: dueStates.count,
            learnedCount: learnedCount,
            dailyGoal: dailyGoal(from: defaults),
            generatedAt: now
        )
    }

    public static func dailyGoal(from defaults: UserDefaults) -> Int {
        if let value = defaults.object(forKey: dailyGoalKey) as? Int, value > 0 {
            return value
        }
        return fallbackDailyGoal
    }

    /// Recomputes and writes the shared snapshot, then reloads the widget
    /// timeline. Call after review commits, sync merges, preference changes,
    /// launch, and foregrounding.
    public static func refreshSharedSnapshot(
        modelContext: ModelContext,
        now: Date = Date()
    ) {
        guard let store = WidgetSnapshotStore.appGroup() else { return }
        let defaults = UserDefaults(
            suiteName: Persistence.appGroupIdentifier
        ) ?? .standard

        // Until preferences move to the app group wholesale, mirror the
        // app-local daily goal so the widget never falls back silently.
        if defaults.object(forKey: dailyGoalKey) == nil,
           let appLocalGoal = UserDefaults.standard.object(
               forKey: dailyGoalKey
           ) as? Int {
            defaults.set(appLocalGoal, forKey: dailyGoalKey)
        }

        guard let snapshot = try? makeSnapshot(
            modelContext: modelContext,
            defaults: defaults,
            now: now
        ) else { return }

        try? store.write(snapshot)
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadTimelines(
            ofKind: WidgetConstants.microDoseKind
        )
        #endif
    }
}

/// Atomically writes and reads the immutable widget snapshot in the app-group
/// container.
public struct WidgetSnapshotStore: Sendable {
    public static let snapshotFilename = "widget-snapshot-v1.json"

    private let containerURL: URL

    public init(containerURL: URL) {
        self.containerURL = containerURL
    }

    public static func appGroup() -> WidgetSnapshotStore? {
        FileManager.default
            .containerURL(
                forSecurityApplicationGroupIdentifier:
                    Persistence.appGroupIdentifier
            )
            .map(WidgetSnapshotStore.init(containerURL:))
    }

    private var fileURL: URL {
        containerURL.appendingPathComponent(Self.snapshotFilename)
    }

    public func write(_ snapshot: WidgetSnapshot) throws {
        try FileManager.default.createDirectory(
            at: containerURL,
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }

    public func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public func remove() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
