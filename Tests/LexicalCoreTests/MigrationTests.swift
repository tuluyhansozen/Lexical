import Foundation
import SwiftData
import Testing
@testable import LexicalCore

/// Progress saved by an earlier version of the app must open in this one.
@MainActor
struct MigrationTests {
    @Test func progressFromTheFirstFormatIsKept() throws {
        let url = URL.temporaryStore()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let addedAt = Date(timeIntervalSince1970: 1_800_000_000)
        try saveFirstFormat(at: url, addedAt: addedAt)

        let store = try LearningStore(
            catalog: .test(),
            container: Storage.open(at: url),
            now: { addedAt.addingTimeInterval(3 * 86_400) }
        )
        #expect(store.levelRank == 420)
        #expect(store.minutesPerDay == 15)
        #expect(store.reminderMinute == 480)
        #expect(store.status(of: .test(id: 7)) == .learning)
        #expect(store.nextReview(of: .test(id: 7)) == addedAt)
        #expect(store.reviews.map(\.wordID) == [7])
        #expect(store.newWordsPerDay == 5)
        #expect(store.interests.isEmpty)

        try store.setNewWordsPerDay(15)
        try store.setInterests([.games])
        store.isPremium = true
        #expect(store.newWordsPerDay == 15)
        #expect(store.interests == [.games])
    }

    private func saveFirstFormat(at url: URL, addedAt: Date) throws {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let profile = SchemaV1.LearnerProfile(levelRank: 420, minutesPerDay: 15, createdAt: addedAt)
        profile.reminderMinute = 480
        context.insert(profile)
        let entry = SchemaV1.WordEntry(wordID: 7, status: .learning)
        entry.addedAt = addedAt
        entry.dueAt = addedAt
        context.insert(entry)
        context.insert(SchemaV1.ReviewRecord(wordID: 7, rating: .good, reviewedAt: addedAt, gapDays: 1, seconds: 6))
        try context.save()
    }
}
