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
    public let dueCard: WidgetDueCard?
    public let learnedCount: Int
    public let dailyGoal: Int
    public let generatedAt: Date

    public init(
        dueCard: WidgetDueCard?,
        learnedCount: Int,
        dailyGoal: Int,
        generatedAt: Date
    ) {
        self.dueCard = dueCard
        self.learnedCount = learnedCount
        self.dailyGoal = dailyGoal
        self.generatedAt = generatedAt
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

        var dueCard: WidgetDueCard?
        let dueStates = states.filter { state in
            guard let nextReviewDate = state.nextReviewDate else { return false }
            return nextReviewDate <= now
        }
        if let firstDue = dueStates.min(by: {
            ($0.nextReviewDate ?? now) < ($1.nextReviewDate ?? now)
        }) {
            let lemma = firstDue.lemma
            let descriptor = FetchDescriptor<LexemeDefinition>(
                predicate: #Predicate { $0.lemma == lemma }
            )
            let definition = try modelContext.fetch(descriptor)
                .first?.basicMeaning ?? "Tap to review this card."
            dueCard = WidgetDueCard(lemma: lemma, definition: definition)
        }

        let learnedCount = states
            .filter { $0.reviewCount > 0 || $0.status == .known }
            .count

        return WidgetSnapshot(
            dueCard: dueCard,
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
}
