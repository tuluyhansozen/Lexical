import Foundation
import SwiftData

typealias LearnerProfile = SchemaV2.LearnerProfile
typealias WordEntry = SchemaV1.WordEntry
typealias ReviewRecord = SchemaV1.ReviewRecord

/// The current stored format. It adds the number of new words a day. Once
/// released it must not change: a new format gets its own schema and a
/// migration stage, so updates keep all progress.
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [LearnerProfile.self, SchemaV1.WordEntry.self, SchemaV1.ReviewRecord.self]
    }

    /// The single learner on this device, with their settings.
    @Model
    final class LearnerProfile {
        /// Frequency rank that new words are chosen from.
        var levelRank: Int
        var minutesPerDay: Int
        /// Chosen with Premium. Nil until the learner chooses.
        var newWordsPerDay: Int?
        /// Minutes after midnight, or nil when the reminder is off.
        var reminderMinute: Int?
        var createdAt: Date

        init(levelRank: Int, minutesPerDay: Int, createdAt: Date) {
            self.levelRank = levelRank
            self.minutesPerDay = minutesPerDay
            self.createdAt = createdAt
        }
    }
}
