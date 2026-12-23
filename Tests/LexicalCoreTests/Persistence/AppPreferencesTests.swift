import CloudKit
import Foundation
import SwiftData
import XCTest
@testable import LexicalCore

final class AppPreferencesTests: XCTestCase {
    private var suiteName: String!
    private var shared: UserDefaults!
    private var legacy: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "app-preferences-\(UUID().uuidString)"
        shared = UserDefaults(suiteName: suiteName)
        legacy = UserDefaults(suiteName: suiteName + "-legacy")
    }

    override func tearDown() {
        shared.removePersistentDomain(forName: suiteName)
        legacy.removePersistentDomain(forName: suiteName + "-legacy")
        super.tearDown()
    }

    func testAppearanceDefaultsToSystemAndRoundTrips() {
        let preferences = AppPreferences(shared: shared, legacy: legacy)
        XCTAssertEqual(preferences.appearance, .system)
        preferences.appearance = .dark
        XCTAssertEqual(AppPreferences(shared: shared, legacy: legacy).appearance, .dark)
    }

    func testLegacyDarkModeMigratesExactlyOnce() {
        legacy.set(true, forKey: AppPreferences.legacyDarkModeKey)
        let preferences = AppPreferences(shared: shared, legacy: legacy)
        preferences.migrateLegacyValuesIfNeeded()
        XCTAssertEqual(preferences.appearance, .dark, "an explicit dark choice survives the migration")
        XCTAssertNil(legacy.object(forKey: AppPreferences.legacyDarkModeKey), "legacy key is consumed")

        preferences.appearance = .light
        legacy.set(true, forKey: AppPreferences.legacyDarkModeKey)
        preferences.migrateLegacyValuesIfNeeded()
        XCTAssertEqual(preferences.appearance, .light, "a second migration must not override a newer choice")
    }

    func testDailyGoalLivesInTheAppGroupAndMigratesFromStandard() {
        legacy.set(7, forKey: AppPreferences.dailyGoalKey)
        let preferences = AppPreferences(shared: shared, legacy: legacy)
        XCTAssertEqual(preferences.dailyGoal, AppPreferences.fallbackDailyGoal, "unmigrated store falls back")
        preferences.migrateLegacyValuesIfNeeded()
        XCTAssertEqual(preferences.dailyGoal, 7)
        XCTAssertEqual(shared.integer(forKey: AppPreferences.dailyGoalKey), 7)

        preferences.dailyGoal = 99
        XCTAssertEqual(preferences.dailyGoal, AppPreferences.dailyGoalRange.upperBound, "clamped")
        preferences.dailyGoal = 0
        XCTAssertEqual(preferences.dailyGoal, AppPreferences.dailyGoalRange.lowerBound)
    }

    func testCloudSyncStatusDerivesFromEnvironmentAndLastSummary() {
        let simulator = CloudKitEnvironmentReport(
            canSync: false, isSimulator: true, hasEntitlement: false, accountStatus: nil, message: "sim"
        )
        XCTAssertEqual(CloudSyncStatus.resolve(report: simulator, lastSummary: nil, isSyncing: false), .unavailable("sim"))
        let signedOut = CloudKitEnvironmentReport(
            canSync: false, isSimulator: false, hasEntitlement: true, accountStatus: .noAccount, message: "no account"
        )
        XCTAssertEqual(CloudSyncStatus.resolve(report: signedOut, lastSummary: nil, isSyncing: false), .signedOut)
        let ready = CloudKitEnvironmentReport(
            canSync: true, isSimulator: false, hasEntitlement: true, accountStatus: .available, message: "ok"
        )
        XCTAssertEqual(CloudSyncStatus.resolve(report: ready, lastSummary: nil, isSyncing: true), .syncing)
        XCTAssertEqual(
            CloudSyncStatus.resolve(report: ready, lastSummary: CloudSyncSummary(success: true, message: "done"), isSyncing: false),
            .synced
        )
        XCTAssertEqual(
            CloudSyncStatus.resolve(report: ready, lastSummary: CloudSyncSummary(success: false, message: "boom"), isSyncing: false),
            .error("boom")
        )
    }

    func testLearningDataEraserRemovesLearnerRowsButKeepsSeedVocabulary() throws {
        let schema = Schema(LexicalSchemaV6.models)
        let container = try ModelContainer(
            for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = ModelContext(container)
        context.insert(LexemeDefinition(lemma: "spectator", rank: 1_000))
        context.insert(MorphologicalRoot(rootId: 1, root: "spec", basicMeaning: "seeing"))
        context.insert(UserProfile(userId: "eraser.user"))
        context.insert(UserWordState(userId: "eraser.user", lemma: "spectator", status: .learning))
        context.insert(ReviewEvent(
            userId: "eraser.user", lemma: "spectator", grade: 3, reviewDate: Date(), durationMs: 1, scheduledDays: 1, reviewState: "good"
        ))
        context.insert(GeneratedContent(
            articleId: UUID().uuidString, title: "t", bodyText: "b", targetWords: [], category: "c", difficultyScore: 0.5
        ))
        context.insert(InterestProfile(selectedTags: ["Science"]))
        try context.save()

        try LearningDataEraser.eraseAll(in: context)

        XCTAssertEqual(try context.fetch(FetchDescriptor<UserWordState>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ReviewEvent>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<GeneratedContent>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<UserProfile>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<InterestProfile>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<LexemeDefinition>()).count, 1, "seed vocabulary is not user data")
        XCTAssertEqual(try context.fetch(FetchDescriptor<MorphologicalRoot>()).count, 1)
    }
}
