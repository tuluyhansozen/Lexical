import Foundation
import LexicalCore
import SwiftData
import XCTest

@MainActor
final class WidgetSnapshotServiceTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "widget-snapshot-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testNoDueCardProducesNilDueCardAndNoGradeAction() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        insertProfile(userId: "widget.user", context: context)

        let snapshot = try WidgetSnapshotService.makeSnapshot(
            modelContext: context,
            defaults: defaults,
            now: Date(timeIntervalSince1970: 1_720_000_000)
        )

        XCTAssertNil(snapshot.dueCard)
    }

    func testDueCardReturnsLemmaAndDefinition() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        insertProfile(userId: "widget.user", context: context)
        let now = Date(timeIntervalSince1970: 1_720_000_000)

        let state = UserWordState(
            userId: "widget.user",
            lemma: "spectator",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(-60),
            reviewCount: 1
        )
        context.insert(state)
        context.insert(
            LexemeDefinition(
                lemma: "spectator",
                basicMeaning: "A person who watches an event."
            )
        )
        try context.save()

        let snapshot = try WidgetSnapshotService.makeSnapshot(
            modelContext: context,
            defaults: defaults,
            now: now
        )

        XCTAssertEqual(snapshot.dueCard?.lemma, "spectator")
        XCTAssertEqual(
            snapshot.dueCard?.definition,
            "A person who watches an event."
        )
    }

    func testDailyGoalComesFromDefaultsNotHardcodedTen() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        insertProfile(userId: "widget.user", context: context)
        defaults.set(7, forKey: WidgetSnapshotService.dailyGoalKey)

        let snapshot = try WidgetSnapshotService.makeSnapshot(
            modelContext: context,
            defaults: defaults,
            now: Date(timeIntervalSince1970: 1_720_000_000)
        )

        XCTAssertEqual(snapshot.dailyGoal, 7)

        defaults.removeObject(forKey: WidgetSnapshotService.dailyGoalKey)
        let fallback = try WidgetSnapshotService.makeSnapshot(
            modelContext: context,
            defaults: defaults,
            now: Date(timeIntervalSince1970: 1_720_000_000)
        )
        XCTAssertEqual(fallback.dailyGoal, 5)
    }

    func testOnlyActiveUserContributesCounts() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        insertProfile(userId: "active.user", context: context)
        let now = Date(timeIntervalSince1970: 1_720_000_000)

        let activeLearned = UserWordState(
            userId: "active.user",
            lemma: "luminous",
            status: .learning,
            reviewCount: 2
        )
        let otherLearned = UserWordState(
            userId: "other.user",
            lemma: "luminous",
            status: .learning,
            reviewCount: 5
        )
        let otherDue = UserWordState(
            userId: "other.user",
            lemma: "arcane",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(-60),
            reviewCount: 1
        )
        let activeIgnored = UserWordState(
            userId: "active.user",
            lemma: "ignoredword",
            status: .ignored,
            reviewCount: 4
        )
        [activeLearned, otherLearned, otherDue, activeIgnored]
            .forEach(context.insert)
        try context.save()

        let snapshot = try WidgetSnapshotService.makeSnapshot(
            modelContext: context,
            defaults: defaults,
            now: now
        )

        XCTAssertEqual(snapshot.learnedCount, 1)
        XCTAssertNil(snapshot.dueCard, "other user's due card must not leak")
    }

    func testSnapshotStoreRoundTripsAtomically() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let store = WidgetSnapshotStore(containerURL: directory)
        let snapshot = WidgetSnapshot(
            dueCard: WidgetDueCard(lemma: "ember", definition: "A glowing coal."),
            learnedCount: 3,
            dailyGoal: 5,
            generatedAt: Date(timeIntervalSince1970: 1_720_000_000)
        )

        XCTAssertNil(store.read())
        try store.write(snapshot)
        XCTAssertEqual(store.read(), snapshot)

        let replacement = WidgetSnapshot(
            dueCard: nil,
            learnedCount: 4,
            dailyGoal: 5,
            generatedAt: Date(timeIntervalSince1970: 1_720_000_100)
        )
        try store.write(replacement)
        XCTAssertEqual(store.read(), replacement)
    }

    func testPendingCommandIsClaimedExactlyOnce() throws {
        let store = makeCommandStore()
        let command = PendingReviewCommand(
            id: UUID().uuidString,
            lemma: "spectator",
            grade: 3,
            createdAt: Date(timeIntervalSince1970: 1_720_000_000)
        )

        try store.stage(command)
        XCTAssertEqual(store.pendingCount(), 1)

        let claimed = store.claimAll()
        XCTAssertEqual(claimed, [command])
        XCTAssertEqual(store.pendingCount(), 0)
        XCTAssertTrue(store.claimAll().isEmpty, "second claim must be empty")

        store.complete(command.id)
        XCTAssertTrue(store.claimAll().isEmpty)
    }

    func testReleasedCommandReturnsToPendingForRetry() throws {
        let store = makeCommandStore()
        let command = PendingReviewCommand(
            id: UUID().uuidString,
            lemma: "spectator",
            grade: 2,
            createdAt: Date(timeIntervalSince1970: 1_720_000_000)
        )

        try store.stage(command)
        XCTAssertEqual(store.claimAll(), [command])

        store.release(command.id)
        XCTAssertEqual(store.claimAll(), [command], "released command retries")
        store.complete(command.id)
        XCTAssertTrue(store.claimAll().isEmpty)
    }

    func testStagingSameCommandIdTwiceStaysIdempotent() throws {
        let store = makeCommandStore()
        let id = UUID().uuidString
        let command = PendingReviewCommand(
            id: id,
            lemma: "spectator",
            grade: 3,
            createdAt: Date(timeIntervalSince1970: 1_720_000_000)
        )

        try store.stage(command)
        try store.stage(command)

        XCTAssertEqual(store.claimAll().count, 1)
    }

    func testWidgetTargetSourcesNeverOpenSwiftData() throws {
        let forbidden = ["import SwiftData", "ModelContainer", "ModelContext"]
        for source in try widgetTargetSources() {
            let contents = try String(contentsOf: source, encoding: .utf8)
            for token in forbidden {
                XCTAssertFalse(
                    contents.contains(token),
                    "\(source.lastPathComponent) must not use \(token); the widget only reads the app-written snapshot"
                )
            }
        }
    }

    func testWidgetDeclarationUsesSharedKindConstant() throws {
        let widgetSource = try widgetTargetSources().first {
            $0.lastPathComponent == "MicroDoseWidget.swift"
        }
        let contents = try String(
            contentsOf: try XCTUnwrap(widgetSource),
            encoding: .utf8
        )
        XCTAssertTrue(
            contents.contains("WidgetConstants.microDoseKind"),
            "widget kind must come from WidgetConstants so reloads cannot silently miss"
        )
        XCTAssertFalse(
            contents.contains("kind: String = \""),
            "widget kind must not be a hardcoded string literal"
        )
    }

    private func widgetTargetSources() throws -> [URL] {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // LexicalCoreTests
            .deletingLastPathComponent()  // repo root
        let widgetDirectory = repoRoot.appendingPathComponent("LexicalWidget")
        let sources = try FileManager.default.contentsOfDirectory(
            at: widgetDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "swift" }
        XCTAssertFalse(sources.isEmpty, "widget sources must exist")
        return sources
    }

    private func makeCommandStore() -> PendingReviewCommandStore {
        PendingReviewCommandStore(
            directoryURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
        )
    }

    private func insertProfile(userId: String, context: ModelContext) {
        context.insert(UserProfile(userId: userId))
        defaults.set(userId, forKey: UserProfile.activeUserDefaultsKey)
        try? context.save()
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV6.models)
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
