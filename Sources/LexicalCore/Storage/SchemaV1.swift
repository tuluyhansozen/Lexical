import Foundation
import SwiftData

/// The first stored format. It must not change, because progress saved in it
/// could no longer be opened.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [LearnerProfile.self, WordEntry.self, ReviewRecord.self]
    }

    /// The single learner on this device, with their settings.
    @Model
    final class LearnerProfile {
        /// Frequency rank that new words are chosen from.
        var levelRank: Int
        var minutesPerDay: Int
        /// Minutes after midnight, or nil when the reminder is off.
        var reminderMinute: Int?
        var createdAt: Date

        init(levelRank: Int, minutesPerDay: Int, createdAt: Date) {
            self.levelRank = levelRank
            self.minutesPerDay = minutesPerDay
            self.createdAt = createdAt
        }
    }

    /// What the learner has decided about a word, and how well they know it.
    @Model
    final class WordEntry {
        @Attribute(.unique) var wordID: Int
        var statusValue: String
        /// Set when the learner adds the word. Counts towards that day's limit.
        var addedAt: Date?
        /// Times the word was recalled on the day it was added.
        var practiceCount: Int
        var reviewCount: Int
        var lastReviewedAt: Date?
        /// Start of the day of the next review, or nil if none is planned.
        var dueAt: Date?
        var stability: Double?
        var difficulty: Double?

        init(wordID: Int, status: WordStatus) {
            self.wordID = wordID
            statusValue = status.rawValue
            practiceCount = 0
            reviewCount = 0
        }
    }

    /// The first answer of a day for a word. Never edited.
    @Model
    final class ReviewRecord {
        var wordID: Int
        var ratingValue: Int
        var reviewedAt: Date
        /// Days since the word was last seen.
        var gapDays: Int
        var seconds: Double

        init(wordID: Int, rating: Rating, reviewedAt: Date, gapDays: Int, seconds: Double) {
            self.wordID = wordID
            ratingValue = rating.rawValue
            self.reviewedAt = reviewedAt
            self.gapDays = gapDays
            self.seconds = seconds
        }
    }
}
