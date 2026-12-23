import AppIntents
import Foundation
import XCTest
@testable import LexicalCore

final class AppIntentRouteTests: XCTestCase {
    private var snapshotStore: WidgetSnapshotStore!
    private var commandStore: PendingReviewCommandStore!
    private var routeStore: PendingRouteStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        // Intents cannot take injected stores, so these tests use the real
        // app-group location and leave it empty afterwards.
        snapshotStore = try XCTUnwrap(WidgetSnapshotStore.appGroup())
        commandStore = try XCTUnwrap(PendingReviewCommandStore.appGroup())
        routeStore = try XCTUnwrap(PendingRouteStore.appGroup())
        drainSharedStores()
    }

    override func tearDown() {
        drainSharedStores()
        super.tearDown()
    }

    // MARK: - PendingRouteStore

    func testStagedRoutesAreClaimedOnceInOrderAcrossStoreInstances() throws {
        let directory = temporaryDirectory()
        let writer = PendingRouteStore(directoryURL: directory)
        let reader = PendingRouteStore(directoryURL: directory)
        let first = try writer.stage(.reviewSession, now: Date(timeIntervalSince1970: 1_720_000_000))
        let second = try writer.stage(.article(id: UUID()), now: Date(timeIntervalSince1970: 1_720_000_010))

        let claimed = reader.claimAll()
        XCTAssertEqual(claimed, [first, second])
        XCTAssertTrue(writer.claimAll().isEmpty, "a claimed route is invisible to every other process")

        reader.release(first.id)
        XCTAssertEqual(writer.claimAll(), [first], "a released route retries")
        writer.complete(first.id)
        writer.complete(second.id)
        XCTAssertTrue(reader.claimAll().isEmpty)
        XCTAssertEqual(reader.pendingCount(), 0)
    }

    func testDiscardAllDropsPendingAndProcessingRoutes() throws {
        let store = PendingRouteStore(directoryURL: temporaryDirectory())
        let claimed = try store.stage(.readingTab)
        _ = store.claimAll()
        try store.stage(.reviewSession)

        store.discardAll()

        XCTAssertTrue(store.claimAll().isEmpty)
        store.release(claimed.id)
        XCTAssertTrue(store.claimAll().isEmpty, "discarded routes never come back")
    }

    func testStagingPostsInProcessNotification() throws {
        let store = PendingRouteStore(directoryURL: temporaryDirectory())
        let staged = expectation(forNotification: PendingRouteStore.stagedNotification, object: nil)
        try store.stage(.promptCard(lemma: "orbit", definition: nil))
        wait(for: [staged], timeout: 1)
    }

    func testPendingRouteRoundTripsEveryCase() throws {
        let store = PendingRouteStore(directoryURL: temporaryDirectory())
        let routes: [AppRoute] = [
            .readingTab, .reviewSession, .article(id: UUID()),
            .promptCard(lemma: "spectator", definition: "one who watches"),
            .promptCard(lemma: "orbit", definition: nil)
        ]
        for route in routes { try store.stage(route) }
        XCTAssertEqual(store.claimAll().map(\.route), routes)
    }

    // MARK: - Intents

    func testStartReviewIntentStagesReviewRouteBeforeOpeningApp() async throws {
        XCTAssertTrue(StartReviewIntent.openAppWhenRun)
        _ = try await StartReviewIntent().perform()
        XCTAssertEqual(routeStore.claimAll().map(\.route), [.reviewSession])
    }

    func testVocabularyQueryReadsSnapshotNeverSwiftData() async throws {
        try snapshotStore.write(makeSnapshot(dueLemmas: ["spectator", "orbit", "ember"]))

        let query = VocabularyItemQuery()
        let suggested = try await query.suggestedEntities()
        XCTAssertEqual(suggested.map(\.lemma), ["spectator", "orbit", "ember"])
        let requested = try await query.entities(for: ["orbit", "missing"])
        XCTAssertEqual(requested.map(\.id), ["orbit"])
    }

    func testGetDueCountIntentReportsSnapshotTotal() async throws {
        try snapshotStore.write(makeSnapshot(dueLemmas: ["a", "b"], dueCount: 14))
        let result = try await GetDueCountIntent().perform()
        XCTAssertEqual(result.value, 14)
    }

    func testGradeCardIntentStagesOneIdempotentCommandForSnapshotCard() async throws {
        try snapshotStore.write(makeSnapshot(dueLemmas: ["spectator"]))
        XCTAssertTrue(GradeCardIntent.openAppWhenRun)

        _ = try await GradeCardIntent(lemma: " Spectator ", grade: 3).perform()
        _ = try await GradeCardIntent(lemma: "spectator", grade: 3).perform()

        let commands = commandStore.claimAll()
        XCTAssertEqual(commands.count, 1, "re-tapping the same widget state must not grade twice")
        XCTAssertEqual(commands.first?.lemma, "spectator")
        XCTAssertEqual(commands.first?.grade, 3)
        commands.forEach { commandStore.complete($0.id) }
    }

    func testGradeCardIntentRejectsCardsNotInSnapshot() async throws {
        try snapshotStore.write(makeSnapshot(dueLemmas: ["spectator"]))

        // Placeholder lemma from the widget gallery, and an out-of-range grade.
        // Both return a dialog (the result type requires one) and stage nothing.
        _ = try await GradeCardIntent(lemma: "Ineffable", grade: 3).perform()
        XCTAssertTrue(commandStore.claimAll().isEmpty)

        _ = try await GradeCardIntent(lemma: "spectator", grade: 9).perform()
        XCTAssertTrue(commandStore.claimAll().isEmpty)
    }

    func testGradeCardIntentRejectsWhenNoSnapshotExists() async throws {
        _ = try await GradeCardIntent(lemma: "spectator", grade: 3).perform()
        XCTAssertTrue(commandStore.claimAll().isEmpty, "nothing is due without an app-written snapshot")
    }

    // MARK: - Snapshot compatibility

    func testLegacySnapshotWithSingleDueCardStillDecodes() throws {
        let legacy = Data("""
        {"dueCard":{"lemma":"ember","definition":"A glowing coal."},"learnedCount":3,"dailyGoal":5,"generatedAt":1720000000}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let snapshot = try decoder.decode(WidgetSnapshot.self, from: legacy)
        XCTAssertEqual(snapshot.dueCard?.lemma, "ember")
        XCTAssertEqual(snapshot.dueCards.map(\.lemma), ["ember"])
        XCTAssertEqual(snapshot.dueCount, 1)
    }

    // MARK: - Helpers

    private func makeSnapshot(dueLemmas: [String], dueCount: Int? = nil) -> WidgetSnapshot {
        WidgetSnapshot(
            dueCards: dueLemmas.map { WidgetDueCard(lemma: $0, definition: "Definition of \($0).") },
            dueCount: dueCount ?? dueLemmas.count,
            learnedCount: 3,
            dailyGoal: 5,
            generatedAt: Date(timeIntervalSince1970: 1_720_000_000)
        )
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func drainSharedStores() {
        routeStore.discardAll()
        commandStore.claimAll().forEach { commandStore.complete($0.id) }
        try? snapshotStore.remove()
    }
}
