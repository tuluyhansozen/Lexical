import Foundation
import SwiftData

typealias LearnerProfile = SchemaV3.LearnerProfile
typealias WordEntry = SchemaV1.WordEntry
typealias ReviewRecord = SchemaV1.ReviewRecord
typealias SavedArticle = SchemaV3.SavedArticle

/// The current stored format. It adds the learner's articles and interests. Once
/// released it must not change: a new format gets its own schema and a migration
/// stage, so updates keep all progress.
enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [LearnerProfile.self, WordEntry.self, ReviewRecord.self, SavedArticle.self]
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
        /// What articles are about. Nil until the learner chooses.
        var interestValues: [String]?
        var createdAt: Date

        init(levelRank: Int, minutesPerDay: Int, createdAt: Date) {
            self.levelRank = levelRank
            self.minutesPerDay = minutesPerDay
            self.createdAt = createdAt
        }
    }

    /// An article that stays readable without a connection.
    @Model
    final class SavedArticle {
        @Attribute(.unique) var articleID: UUID
        /// The `Article` as JSON.
        var content: Data
        var receivedAt: Date
        /// When the server writes the next article, without and with Premium.
        var nextWithoutPremium: Date
        var nextWithPremium: Date
        /// When the learner finished the recall check at the end.
        var checkedAt: Date?

        init(articleID: UUID, content: Data, receivedAt: Date, nextWithoutPremium: Date, nextWithPremium: Date) {
            self.articleID = articleID
            self.content = content
            self.receivedAt = receivedAt
            self.nextWithoutPremium = nextWithoutPremium
            self.nextWithPremium = nextWithPremium
        }
    }
}
