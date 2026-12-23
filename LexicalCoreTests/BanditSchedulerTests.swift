import Foundation
import SwiftData
import UserNotifications
import XCTest
@testable import LexicalCore

@MainActor
final class BanditSchedulerTests: XCTestCase {
    private let activeUserDefaultsKey = UserProfile.activeUserDefaultsKey

    func testArticleReadyTapPreservesExactIDAndConsumesOnce() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let id = UUID()
        let response = try makeNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: ["route": BanditScheduler.routeReadingTab, "article_id": id.uuidString]
        )
        scheduler.handleNotificationResponse(response)
        XCTAssertEqual(routes.claimAll().map(\.route), [.article(id: id)])
        XCTAssertTrue(routes.claimAll().isEmpty)
    }

    func testNonDefaultActionStagesNothing() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let response = try makeNotificationResponse(
            actionIdentifier: UNNotificationDismissActionIdentifier,
            userInfo: ["route": BanditScheduler.routeReviewSession]
        )
        scheduler.handleNotificationResponse(response)
        XCTAssertEqual(routes.pendingCount(), 0)
    }

    override func setUp() {
        super.setUp()
        clearPersistedStoreFiles()
        clearBanditDefaults()
        clearActiveUserDefaults()
    }

    override func tearDown() {
        clearPersistedStoreFiles()
        clearBanditDefaults()
        clearActiveUserDefaults()
        super.tearDown()
    }

    // MARK: - Cadence: at most one reminder per day

    func testActiveUserGetsExactlyOneReviewReminderPerDayWhenCardsAreDue() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: now,
            dueReviewDates: [now.addingTimeInterval(-60)],
            horizonDays: 14,
            calendar: calendar
        )

        // Days 0–10 daily, then the weekly nudge on day 11; days 12–13 are quiet.
        XCTAssertEqual(plan.count, 12)
        XCTAssertEqual(Set(plan.map { $0.dateComponents.day }).count, plan.count, "one reminder per calendar day")
        XCTAssertTrue(plan.allSatisfy { $0.deliveryKind == .reviewReminder })
        XCTAssertTrue(plan.allSatisfy { $0.dueCount == 1 })
    }

    func testNoDueWorkloadYieldsSuggestionUntilCardsBecomeDue() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!
        let dueInThreeDays = calendar.date(byAdding: .day, value: 3, to: now)!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: now,
            dueReviewDates: [dueInThreeDays],
            horizonDays: 5,
            calendar: calendar
        )

        XCTAssertEqual(plan.map(\.deliveryKind), [.suggestion, .suggestion, .suggestion, .reviewReminder, .reviewReminder])
        XCTAssertEqual(plan.map(\.dueCount), [0, 0, 0, 1, 1])
    }

    func testExtendedInactivityDropsToOneWeeklyNudge() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!
        let lastInteractive = calendar.date(byAdding: .day, value: -11, to: now)!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: lastInteractive,
            dueReviewDates: [lastInteractive],
            horizonDays: 21,
            calendar: calendar
        )

        XCTAssertEqual(plan.map(\.identifier), [
            "LEXICAL_REMINDER_20260220_2000",
            "LEXICAL_REMINDER_20260227_2000",
            "LEXICAL_REMINDER_20260306_2000"
        ])
    }

    func testQuietHoursMoveTheReminderToWhenQuietHoursEnd() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!
        let cadence = ReminderCadence(reminderHour: 23, quietHoursStart: 22, quietHoursEnd: 8)

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: now,
            cadence: cadence,
            horizonDays: 1,
            calendar: calendar
        )

        XCTAssertEqual(plan.map(\.identifier), ["LEXICAL_REMINDER_20260220_0800"])
        XCTAssertEqual(ReminderCadence(reminderHour: 13, quietHoursStart: 12, quietHoursEnd: 14).deliveryHour, 14)
        XCTAssertEqual(ReminderCadence(reminderHour: 20, quietHoursStart: 22, quietHoursEnd: 8).deliveryHour, 20)
    }

    func testReminderCadenceReadsChosenQuietHoursFromDefaults() {
        let suite = "cadence-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(ReminderCadence(defaults: defaults), ReminderCadence())

        defaults.set(21, forKey: ReminderCadence.quietHoursStartKey)
        defaults.set(9, forKey: ReminderCadence.quietHoursEndKey)
        XCTAssertEqual(ReminderCadence(defaults: defaults).deliveryHour, 20)
        defaults.set(19, forKey: ReminderCadence.quietHoursStartKey)
        XCTAssertEqual(ReminderCadence(defaults: defaults).deliveryHour, 9)
    }

    func testReminderIdentifiersAreDeterministicByDateAndHour() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: now,
            horizonDays: 1,
            calendar: calendar
        )

        XCTAssertEqual(plan.map(\.identifier), ["LEXICAL_REMINDER_20260220_2000"])
    }

    func testReviewedTodayReceivesNoReminderToday() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!
        let reviewedDay = Set([calendar.startOfDay(for: now)])

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: now,
            reviewedInteractiveDays: reviewedDay,
            dueReviewDates: [now],
            horizonDays: 2,
            calendar: calendar
        )

        XCTAssertEqual(plan.map(\.identifier), ["LEXICAL_REMINDER_20260221_2000"])
    }

    func testLastInteractiveReviewDateIgnoresImplicitExposure() throws {
        let originalContainer = Persistence.sharedModelContainer
        defer { Persistence.sharedModelContainer = originalContainer }

        Persistence.sharedModelContainer = try makeInMemoryContainer()
        let scheduler = BanditScheduler()
        let context = Persistence.sharedModelContainer.mainContext
        let userId = uniqueUserID(prefix: "bandit.interactive")
        let active = UserProfile(userId: userId, lexicalRank: 1_200)
        context.insert(active)
        try context.save()
        setActiveUser(userId)

        let now = Date()
        let interactiveDate = Calendar.current.date(byAdding: .day, value: -5, to: now)!
        let implicitDate = Calendar.current.date(byAdding: .day, value: -1, to: now)!

        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "alpha",
                grade: 3,
                reviewDate: interactiveDate,
                durationMs: 600,
                scheduledDays: 1.0,
                reviewState: "good"
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "beta",
                grade: 3,
                reviewDate: implicitDate,
                durationMs: 600,
                scheduledDays: 1.0,
                reviewState: ReviewEvent.implicitExposureState
            )
        )
        try context.save()

        let latest = scheduler.latestInteractiveReviewDate(userId: userId, modelContext: context)
        XCTAssertEqual(latest, interactiveDate)
    }

    func testNoInteractiveHistoryDefaultsToDayZeroInactivity() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: nil,
            horizonDays: 14,
            calendar: calendar
        )

        XCTAssertEqual(plan.count, 12)
    }

    func testInactivityDaysComputedFromLatestInteractiveEvent() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!
        let lastInteractive = calendar.date(byAdding: .day, value: -5, to: now)!

        let plan = scheduler.buildReminderPlan(
            now: now,
            lastInteractiveDate: lastInteractive,
            horizonDays: 1,
            calendar: calendar
        )

        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan.first?.identifier, "LEXICAL_REMINDER_20260220_2000")
    }

    func testSyncSchedulesRollingReminderRequestsInsteadOfRepeatingFixedThree() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )

        let scheduled = scheduler.debugReminderIdentifiersForTesting()
        XCTAssertEqual(scheduled.count, 12)
        XCTAssertTrue(scheduled.allSatisfy { $0.hasPrefix(BanditScheduler.reminderIdentifierPrefix) })
    }

    func testSyncIsIdempotentForRollingIdentifiers() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )
        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )

        let identifiers = scheduler.debugReminderIdentifiersForTesting()
        XCTAssertEqual(identifiers.count, Set(identifiers).count)
        XCTAssertEqual(identifiers.count, 12)
    }

    func testSyncRemovesLegacyReminderIdentifiers() {
        let scheduler = BanditScheduler()
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        UserDefaults.standard.set([
            "LEXICAL_REMINDER_0900",
            "LEXICAL_REMINDER_1400",
            "LEXICAL_REMINDER_2000"
        ], forKey: "bandit_test_reminder_ids_v1")

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )

        let identifiers = scheduler.debugReminderIdentifiersForTesting()
        XCTAssertFalse(identifiers.contains("LEXICAL_REMINDER_0900"))
        XCTAssertFalse(identifiers.contains("LEXICAL_REMINDER_1400"))
        XCTAssertFalse(identifiers.contains("LEXICAL_REMINDER_2000"))
    }

    func testToggleOffCancelsRemindersArticleReadyAndStagedRoutes() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 20, hour: 0, minute: 1))!

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )
        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1", title: "Fresh", notificationsEnabled: true, appIsActive: false
        )
        try routes.stage(.reviewSession)
        XCTAssertFalse(scheduler.debugReminderIdentifiersForTesting().isEmpty)
        XCTAssertFalse(scheduler.debugArticleReadyIdentifiersForTesting().isEmpty)

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: false,
            authorizationStatusOverride: .authorized,
            nowOverride: now,
            lastInteractiveDateOverride: now,
            calendar: calendar
        )

        XCTAssertTrue(scheduler.debugReminderIdentifiersForTesting().isEmpty)
        XCTAssertTrue(scheduler.debugArticleReadyIdentifiersForTesting().isEmpty)
        XCTAssertEqual(routes.pendingCount(), 0)
    }

    func testArticleReadyIdentifiersShareTheKnownPrefix() {
        let scheduler = BanditScheduler()
        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1", title: "Fresh", notificationsEnabled: true, appIsActive: false
        )
        XCTAssertTrue(scheduler.debugArticleReadyIdentifiersForTesting().allSatisfy {
            $0.hasPrefix(BanditScheduler.articleReadyIdentifierPrefix)
        })
    }

    // MARK: - Actions

    func testNotificationCategoriesExposeStableActions() {
        let categories = Dictionary(
            uniqueKeysWithValues: BanditScheduler.notificationCategories().map { ($0.identifier, $0.actions.map(\.identifier)) }
        )
        XCTAssertEqual(categories[BanditScheduler.reminderCategoryIdentifier], [NotificationAction.reviewNow])
        XCTAssertEqual(
            categories[BanditScheduler.suggestionCategoryIdentifier],
            [NotificationAction.revealWord, NotificationAction.addToDeck, NotificationAction.ignoreWord]
        )
        XCTAssertEqual(categories[BanditScheduler.articleReadyCategoryIdentifier], [NotificationAction.readArticle])
    }

    func testDefaultAndActionTapsProduceTypedOutcomes() {
        let id = UUID()
        let suggestion: [AnyHashable: Any] = [
            "route": BanditScheduler.routePromptCard, "lemma": " Orbit ", "definition": "Path around a body"
        ]
        let promptPayload = NotificationTriagePayload(lemma: " Orbit ", definition: "Path around a body", rank: nil)

        XCTAssertEqual(
            BanditScheduler.notificationOutcome(
                actionIdentifier: NotificationAction.reviewNow, userInfo: ["route": BanditScheduler.routeReviewSession]
            ),
            .route(.reviewSession)
        )
        XCTAssertEqual(
            BanditScheduler.notificationOutcome(actionIdentifier: NotificationAction.revealWord, userInfo: suggestion),
            .route(.promptCard(lemma: "orbit", definition: "Path around a body"))
        )
        XCTAssertEqual(
            BanditScheduler.notificationOutcome(actionIdentifier: NotificationAction.addToDeck, userInfo: suggestion),
            .addToDeck(promptPayload)
        )
        XCTAssertEqual(
            BanditScheduler.notificationOutcome(actionIdentifier: NotificationAction.ignoreWord, userInfo: suggestion),
            .ignoreWord(promptPayload)
        )
        XCTAssertEqual(
            BanditScheduler.notificationOutcome(
                actionIdentifier: NotificationAction.readArticle,
                userInfo: ["route": BanditScheduler.routeReadingTab, "article_id": id.uuidString]
            ),
            .route(.article(id: id))
        )
        XCTAssertNil(
            BanditScheduler.notificationOutcome(
                actionIdentifier: UNNotificationDismissActionIdentifier, userInfo: ["route": BanditScheduler.routeReviewSession]
            )
        )
        XCTAssertNil(
            BanditScheduler.notificationOutcome(
                actionIdentifier: NotificationAction.addToDeck, userInfo: ["route": BanditScheduler.routePromptCard]
            ),
            "an action without a lemma cannot mutate the deck"
        )
    }

    func testAddToDeckActionWritesLearningStateWithoutStagingARoute() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = uniqueUserID(prefix: "bandit.action")
        context.insert(UserProfile(userId: userId, lexicalRank: 1_000))
        try context.save()
        setActiveUser(userId)

        let response = try makeNotificationResponse(
            actionIdentifier: NotificationAction.addToDeck,
            userInfo: ["route": BanditScheduler.routePromptCard, "lemma": "Orbit", "definition": "Path around a body"]
        )
        scheduler.handleNotificationResponse(response, modelContext: context)

        let states = try context.fetch(FetchDescriptor<UserWordState>())
        XCTAssertEqual(states.map(\.lemma), ["orbit"])
        XCTAssertEqual(states.first?.status, .learning)
        XCTAssertEqual(routes.pendingCount(), 0)
    }

    func testToggleStateNeverShowsOnWhenSystemDenied() {
        XCTAssertEqual(
            NotificationToggleState(preferenceEnabled: true, authorizationStatus: .denied),
            NotificationToggleState(isOn: false, isDeniedBySystem: true)
        )
        XCTAssertEqual(
            NotificationToggleState(preferenceEnabled: true, authorizationStatus: .authorized),
            NotificationToggleState(isOn: true, isDeniedBySystem: false)
        )
        XCTAssertEqual(
            NotificationToggleState(preferenceEnabled: false, authorizationStatus: .denied),
            NotificationToggleState(isOn: false, isDeniedBySystem: true)
        )
        XCTAssertEqual(
            NotificationToggleState(preferenceEnabled: false, authorizationStatus: .authorized),
            NotificationToggleState(isOn: false, isDeniedBySystem: false)
        )
    }

    func testDeniedAuthorizationSkipsReminderScheduling() {
        let scheduler = BanditScheduler()

        scheduler.syncOutOfAppReminderNotifications(
            notificationsEnabled: true,
            authorizationStatusOverride: .denied,
            nowOverride: Date(),
            lastInteractiveDateOverride: Date()
        )

        XCTAssertTrue(scheduler.debugReminderIdentifiersForTesting().isEmpty)
    }

    func testReminderTapStagesReviewSessionRoute() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let response = try makeNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: [
                "route": BanditScheduler.routeReviewSession
            ]
        )

        scheduler.handleNotificationResponse(response)
        XCTAssertEqual(routes.claimAll().map(\.route), [.reviewSession])
    }

    func testSuggestionTapStagesNormalizedPromptCardRoute() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let response = try makeNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: [
                "route": BanditScheduler.routePromptCard,
                "lemma": " Orbit ",
                "definition": "Path around a body",
                "rank": 1200
            ]
        )

        scheduler.handleNotificationResponse(response)
        XCTAssertEqual(
            routes.claimAll().map(\.route),
            [.promptCard(lemma: "orbit", definition: "Path around a body")]
        )
    }

    func testForegroundSuppressionIncludesSuggestionCategory() {
        XCTAssertTrue(
            BanditScheduler.foregroundSuppressedCategories.contains(
                BanditScheduler.suggestionCategoryIdentifier
            )
        )
    }

    func testArticleReadyScheduledWhenGenerationCompletesOutOfApp() {
        let scheduler = BanditScheduler()

        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1",
            title: "Fresh Lexical Article",
            notificationsEnabled: true,
            appIsActive: false
        )

        XCTAssertEqual(
            scheduler.debugArticleReadyIdentifiersForTesting(),
            ["LEXICAL_ARTICLE_READY_article-1"]
        )
    }

    func testArticleReadyNotScheduledWhenAppActive() {
        let scheduler = BanditScheduler()

        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1",
            title: "Fresh Lexical Article",
            notificationsEnabled: true,
            appIsActive: true
        )

        XCTAssertTrue(scheduler.debugArticleReadyIdentifiersForTesting().isEmpty)
    }

    func testArticleReadyIdentifierDedupesPerArticleId() {
        let scheduler = BanditScheduler()

        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1",
            title: "Fresh Lexical Article",
            notificationsEnabled: true,
            appIsActive: false
        )
        scheduler.scheduleArticleReadyNotificationIfNeeded(
            articleId: "article-1",
            title: "Fresh Lexical Article",
            notificationsEnabled: true,
            appIsActive: false
        )

        XCTAssertEqual(
            scheduler.debugArticleReadyIdentifiersForTesting(),
            ["LEXICAL_ARTICLE_READY_article-1"]
        )
    }

    func testArticleReadyTapWithoutIDStagesReadingTab() throws {
        let routes = makeRouteStore()
        let scheduler = BanditScheduler(pendingRoutes: routes)
        let response = try makeNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: [
                "route": BanditScheduler.routeReadingTab
            ]
        )

        scheduler.handleNotificationResponse(response)
        XCTAssertEqual(routes.claimAll().map(\.route), [.readingTab])
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV3.models)
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func makeNotificationResponse(
        actionIdentifier: String,
        userInfo: [AnyHashable: Any]
    ) throws -> UNNotificationResponse {
        guard let notificationType = NSClassFromString("UNNotification") as? NSObject.Type,
              let responseType = NSClassFromString("UNNotificationResponse") as? NSObject.Type else {
            throw TestError.runtimeClassUnavailable
        }

        let content = UNMutableNotificationContent()
        content.userInfo = userInfo
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)

        let notificationObject = notificationType.init()
        notificationObject.setValue(request, forKey: "request")

        let responseObject = responseType.init()
        responseObject.setValue(actionIdentifier, forKey: "actionIdentifier")
        responseObject.setValue(notificationObject, forKey: "notification")

        guard let response = responseObject as? UNNotificationResponse else {
            throw TestError.responseCastFailed
        }
        return response
    }

    private func setActiveUser(_ userId: String) {
        if let suiteDefaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) {
            suiteDefaults.set(userId, forKey: activeUserDefaultsKey)
        }
        UserDefaults.standard.set(userId, forKey: activeUserDefaultsKey)
    }

    private func clearActiveUserDefaults() {
        if let suiteDefaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) {
            suiteDefaults.removeObject(forKey: activeUserDefaultsKey)
        }
        UserDefaults.standard.removeObject(forKey: activeUserDefaultsKey)
    }

    private func clearBanditDefaults() {
        let defaults = UserDefaults.standard
        [
            "bandit_test_reminder_ids_v1",
            "bandit_test_article_ready_ids_v1"
        ].forEach { defaults.removeObject(forKey: $0) }
    }

    private func makeRouteStore() -> PendingRouteStore {
        PendingRouteStore(
            directoryURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        )
    }

    private func clearPersistedStoreFiles() {
        let fileManager = FileManager.default
        var storeURLs: [URL] = []

        if let sharedURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: Persistence.appGroupIdentifier) {
            storeURLs.append(sharedURL.appendingPathComponent("Lexical.sqlite"))
        }
        storeURLs.append(URL.documentsDirectory.appendingPathComponent("Lexical.sqlite"))

        for storeURL in storeURLs {
            let siblings = [
                storeURL,
                URL(fileURLWithPath: storeURL.path + "-shm"),
                URL(fileURLWithPath: storeURL.path + "-wal")
            ]

            for url in siblings where fileManager.fileExists(atPath: url.path) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    private func uniqueUserID(prefix: String) -> String {
        "\(prefix).\(UUID().uuidString.lowercased())"
    }

    private enum TestError: Error {
        case runtimeClassUnavailable
        case responseCastFailed
    }
}
