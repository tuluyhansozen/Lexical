import Foundation
import UserNotifications
import SwiftData

/// Stable action identifiers registered on the notification categories.
public enum NotificationAction {
    public static let reviewNow = "LEXICAL_REVIEW_NOW"
    public static let revealWord = "LEXICAL_REVEAL_WORD"
    public static let addToDeck = "LEXICAL_ADD_TO_DECK"
    public static let ignoreWord = "LEXICAL_IGNORE_WORD"
    public static let readArticle = "LEXICAL_READ_ARTICLE"
}

/// What a notification tap or action asks the app to do.
public enum NotificationOutcome: Equatable {
    case route(AppRoute)
    case addToDeck(NotificationTriagePayload)
    case ignoreWord(NotificationTriagePayload)
}

/// One reminder per day, at `reminderHour` unless that falls inside the
/// user's quiet hours, in which case it moves to when quiet hours end.
public struct ReminderCadence: Equatable, Sendable {
    public static let reminderHourKey = "reminderHour"
    public static let quietHoursStartKey = "quietHoursStart"
    public static let quietHoursEndKey = "quietHoursEnd"

    public var reminderHour: Int
    public var quietHoursStart: Int
    public var quietHoursEnd: Int

    public init(reminderHour: Int = 20, quietHoursStart: Int = 22, quietHoursEnd: Int = 8) {
        self.reminderHour = Self.clampHour(reminderHour)
        self.quietHoursStart = Self.clampHour(quietHoursStart)
        self.quietHoursEnd = Self.clampHour(quietHoursEnd)
    }

    public init(defaults: UserDefaults) {
        let fallback = ReminderCadence()
        self.init(
            reminderHour: defaults.object(forKey: Self.reminderHourKey) as? Int ?? fallback.reminderHour,
            quietHoursStart: defaults.object(forKey: Self.quietHoursStartKey) as? Int ?? fallback.quietHoursStart,
            quietHoursEnd: defaults.object(forKey: Self.quietHoursEndKey) as? Int ?? fallback.quietHoursEnd
        )
    }

    public var deliveryHour: Int {
        isQuiet(hour: reminderHour) ? quietHoursEnd : reminderHour
    }

    func isQuiet(hour: Int) -> Bool {
        if quietHoursStart == quietHoursEnd { return false }
        if quietHoursStart < quietHoursEnd { return (quietHoursStart..<quietHoursEnd).contains(hour) }
        return hour >= quietHoursStart || hour < quietHoursEnd // wraps past midnight
    }

    private static func clampHour(_ hour: Int) -> Int { min(23, max(0, hour)) }
}

/// How the Settings toggle must render: a preference cannot look enabled
/// while the system has denied delivery.
public struct NotificationToggleState: Equatable {
    public let isOn: Bool
    public let isDeniedBySystem: Bool

    public init(isOn: Bool, isDeniedBySystem: Bool) {
        self.isOn = isOn
        self.isDeniedBySystem = isDeniedBySystem
    }

    public init(preferenceEnabled: Bool, authorizationStatus: UNAuthorizationStatus) {
        let denied = authorizationStatus == .denied
        self.init(isOn: preferenceEnabled && !denied, isDeniedBySystem: denied)
    }
}

public final class BanditScheduler: NSObject, ObservableObject {
    public static let shared = BanditScheduler()

    /// UI-test seam: forces the authorization status the app observes.
    nonisolated(unsafe) public static var authorizationStatusOverrideForUITests: UNAuthorizationStatus?

    public static let reminderIdentifierPrefix = "LEXICAL_REMINDER_"
    public static let articleReadyIdentifierPrefix = "LEXICAL_ARTICLE_READY_"

    public static let reminderCategoryIdentifier = "LEXICAL_REMINDER_CATEGORY"
    public static let suggestionCategoryIdentifier = "LEXICAL_SUGGESTION_CATEGORY"
    public static let articleReadyCategoryIdentifier = "LEXICAL_ARTICLE_READY_CATEGORY"

    public static let routeReviewSession = "review_session"
    public static let routePromptCard = "prompt_card"
    public static let routeReadingTab = "reading_tab"

    public static let foregroundSuppressedCategories: Set<String> = [
        reminderCategoryIdentifier,
        suggestionCategoryIdentifier,
        articleReadyCategoryIdentifier
    ]

    private let pendingRoutes: PendingRouteStore?
    private let testReminderIDsKey = "bandit_test_reminder_ids_v1"
    private let testArticleReadyIDsKey = "bandit_test_article_ready_ids_v1"

    enum ReminderDeliveryKind: Equatable {
        case suggestion
        case reviewReminder
    }

    struct ReminderRequestPlan: Equatable {
        let identifier: String
        let dateComponents: DateComponents
        let deliveryKind: ReminderDeliveryKind
        let dueCount: Int
    }

    public convenience override init() {
        self.init(pendingRoutes: .appGroup())
    }

    public init(pendingRoutes: PendingRouteStore?) {
        self.pendingRoutes = pendingRoutes
        super.init()
        setupNotifications()
    }

    private func setupNotifications() {
        if isRunningTests {
            return
        }

        UNUserNotificationCenter.current().setNotificationCategories(Self.notificationCategories())
    }

    public static func notificationCategories() -> Set<UNNotificationCategory> {
        let reminder = UNNotificationCategory(
            identifier: reminderCategoryIdentifier,
            actions: [
                UNNotificationAction(
                    identifier: NotificationAction.reviewNow,
                    title: String(localized: "Review now", bundle: .lexicalCore),
                    options: [.foreground]
                )
            ],
            intentIdentifiers: [],
            options: []
        )
        let suggestion = UNNotificationCategory(
            identifier: suggestionCategoryIdentifier,
            actions: [
                UNNotificationAction(
                    identifier: NotificationAction.revealWord,
                    title: String(localized: "Reveal word", bundle: .lexicalCore),
                    options: [.foreground]
                ),
                UNNotificationAction(
                    identifier: NotificationAction.addToDeck,
                    title: String(localized: "Add to deck", bundle: .lexicalCore),
                    options: []
                ),
                UNNotificationAction(
                    identifier: NotificationAction.ignoreWord,
                    title: String(localized: "Ignore word", bundle: .lexicalCore),
                    options: [.destructive]
                )
            ],
            intentIdentifiers: [],
            options: []
        )
        let articleReady = UNNotificationCategory(
            identifier: articleReadyCategoryIdentifier,
            actions: [
                UNNotificationAction(
                    identifier: NotificationAction.readArticle,
                    title: String(localized: "Read article", bundle: .lexicalCore),
                    options: [.foreground]
                )
            ],
            intentIdentifiers: [],
            options: []
        )
        return [reminder, suggestion, articleReady]
    }

    private var isRunningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil {
            return true
        }

        return ProcessInfo.processInfo.arguments.contains { argument in
            argument.localizedCaseInsensitiveContains("xctest")
        }
    }

    public func requestNotificationAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]
            )
            print("BanditScheduler: notification authorization granted=\(granted)")
            return granted
        } catch {
            print("BanditScheduler: notification authorization request failed: \(error)")
            return false
        }
    }

    public func notificationAuthorizationStatus() async -> UNAuthorizationStatus {
        if let override = Self.authorizationStatusOverrideForUITests { return override }
        return await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    @MainActor
    public func syncOutOfAppReminderNotifications(notificationsEnabled: Bool) {
        if isRunningTests {
            syncOutOfAppReminderNotifications(
                notificationsEnabled: notificationsEnabled,
                authorizationStatusOverride: .authorized,
                nowOverride: Date(),
                lastInteractiveDateOverride: Date()
            )
            return
        }

        Task { @MainActor in
            let status = await notificationAuthorizationStatus()
            syncOutOfAppReminderNotifications(
                notificationsEnabled: notificationsEnabled,
                authorizationStatusOverride: status,
                nowOverride: Date()
            )
        }
    }

    /// Cancels every pending and delivered app-owned notification (reminders,
    /// suggestions, article-ready) and drops routes staged by any of them.
    @MainActor
    public func cancelAppOwnedNotifications() {
        pendingRoutes?.discardAll()
        if isRunningTests {
            UserDefaults.standard.removeObject(forKey: testReminderIDsKey)
            UserDefaults.standard.removeObject(forKey: testArticleReadyIDsKey)
            return
        }

        // The center isn't Sendable, so each callback fetches it rather than capturing it.
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let ids = requests.filter(Self.isAppOwnedRequest).map(\.identifier)
            if !ids.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
        }
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let ids = delivered.map(\.request).filter(Self.isAppOwnedRequest).map(\.identifier)
            if !ids.isEmpty { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }

    @MainActor
    func syncOutOfAppReminderNotifications(
        notificationsEnabled: Bool,
        authorizationStatusOverride: UNAuthorizationStatus? = nil,
        nowOverride: Date? = nil,
        lastInteractiveDateOverride: Date? = nil,
        interactiveReviewDatesOverride: [Date]? = nil,
        dueReviewDatesOverride: [Date]? = nil,
        calendar: Calendar = .current
    ) {
        let referenceDate = nowOverride ?? Date()
        let cadence = ReminderCadence(defaults: .standard)

        if isRunningTests {
            let status = authorizationStatusOverride ?? .authorized
            if notificationsEnabled && authorizationAllowsDelivery(status) {
                let plans = buildReminderPlan(
                    now: referenceDate,
                    lastInteractiveDate: lastInteractiveDateOverride,
                    reviewedInteractiveDays: normalizedDaySet(from: interactiveReviewDatesOverride ?? [], calendar: calendar),
                    dueReviewDates: dueReviewDatesOverride ?? [],
                    cadence: cadence,
                    horizonDays: 14,
                    calendar: calendar
                )
                UserDefaults.standard.set(plans.map(\.identifier), forKey: testReminderIDsKey)
            } else {
                cancelAppOwnedNotifications()
            }
            return
        }

        let status = authorizationStatusOverride ?? .notDetermined
        guard notificationsEnabled, authorizationAllowsDelivery(status) else {
            cancelAppOwnedNotifications()
            return
        }

        let modelContext = ModelContext(Persistence.sharedModelContainer)
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let userId = activeProfile.userId
        let lastInteractiveDate = lastInteractiveDateOverride
            ?? latestInteractiveReviewDate(userId: userId, modelContext: modelContext)
        let reviewedInteractiveDays = normalizedDaySet(
            from: interactiveReviewDatesOverride ?? interactiveReviewDates(userId: userId, modelContext: modelContext),
            calendar: calendar
        )
        let dueReviewDates = dueReviewDatesOverride ?? dueReviewDates(userId: userId, modelContext: modelContext)

        let plans = buildReminderPlan(
            now: referenceDate,
            lastInteractiveDate: lastInteractiveDate,
            reviewedInteractiveDays: reviewedInteractiveDays,
            dueReviewDates: dueReviewDates,
            cadence: cadence,
            horizonDays: 14,
            calendar: calendar
        )
        let suggestionPayloadByIdentifier = suggestionPayloadByPlanIdentifier(
            plans: plans,
            modelContext: modelContext,
            calendar: calendar
        )
        scheduleReminderPlans(
            plans,
            suggestionPayloadByIdentifier: suggestionPayloadByIdentifier,
            dailyGoal: AppPreferences.shared.dailyGoal
        )
    }

    @MainActor
    public func scheduleArticleReadyNotificationIfNeeded(
        articleId: String,
        title: String,
        notificationsEnabled: Bool,
        appIsActive: Bool
    ) {
        if isRunningTests {
            scheduleArticleReadyNotificationIfNeeded(
                articleId: articleId,
                title: title,
                notificationsEnabled: notificationsEnabled,
                appIsActive: appIsActive,
                authorizationStatusOverride: .authorized
            )
            return
        }

        Task { @MainActor in
            let status = await notificationAuthorizationStatus()
            scheduleArticleReadyNotificationIfNeeded(
                articleId: articleId,
                title: title,
                notificationsEnabled: notificationsEnabled,
                appIsActive: appIsActive,
                authorizationStatusOverride: status
            )
        }
    }

    @MainActor
    func scheduleArticleReadyNotificationIfNeeded(
        articleId: String,
        title: String,
        notificationsEnabled: Bool,
        appIsActive: Bool,
        authorizationStatusOverride: UNAuthorizationStatus? = nil
    ) {
        guard notificationsEnabled else { return }
        guard !appIsActive else { return }

        let normalizedArticleId = articleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedArticleId.isEmpty else { return }

        let status = authorizationStatusOverride ?? .notDetermined
        guard authorizationAllowsDelivery(status) else { return }

        let identifier = Self.articleReadyIdentifierPrefix + normalizedArticleId

        if isRunningTests {
            var ids = debugArticleReadyIdentifiersForTesting()
            if !ids.contains(identifier) {
                ids.append(identifier)
                UserDefaults.standard.set(ids, forKey: testArticleReadyIDsKey)
            }
            return
        }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = UNMutableNotificationContent()
        content.title = String(localized: "New article is ready", bundle: .lexicalCore)
        content.body = trimmedTitle.isEmpty
            ? String(localized: "Your latest reading article is ready.", bundle: .lexicalCore)
            : trimmedTitle
        content.sound = .default
        content.categoryIdentifier = Self.articleReadyCategoryIdentifier
        content.userInfo = [
            "route": Self.routeReadingTab,
            "article_id": normalizedArticleId
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("BanditScheduler: failed to schedule article-ready notification: \(error)")
            }
        }
    }

    func debugReminderIdentifiersForTesting() -> [String] {
        UserDefaults.standard.stringArray(forKey: testReminderIDsKey) ?? []
    }

    func debugArticleReadyIdentifiersForTesting() -> [String] {
        UserDefaults.standard.stringArray(forKey: testArticleReadyIDsKey) ?? []
    }

    /// Applies a tapped notification or action: foreground outcomes stage an
    /// `AppRoute` that `AppRouter` consumes; deck actions write immediately.
    @MainActor
    public func handleNotificationResponse(_ response: UNNotificationResponse, modelContext: ModelContext? = nil) {
        let userInfo = response.notification.request.content.userInfo
        guard let outcome = Self.notificationOutcome(actionIdentifier: response.actionIdentifier, userInfo: userInfo) else {
            return
        }
        do {
            switch outcome {
            case .route(let route):
                try pendingRoutes?.stage(route)
            case .addToDeck(let payload):
                let context = modelContext ?? ModelContext(Persistence.sharedModelContainer)
                try NotificationTriageService().addToDeck(payload, modelContext: context)
            case .ignoreWord(let payload):
                let context = modelContext ?? ModelContext(Persistence.sharedModelContainer)
                try NotificationTriageService().ignoreWord(payload, modelContext: context)
            }
        } catch {
            print("BanditScheduler: notification action failed: \(error)")
        }
    }

    public static func notificationOutcome(actionIdentifier: String, userInfo: [AnyHashable: Any]) -> NotificationOutcome? {
        let payload = NotificationTriageService().payload(from: userInfo)
        switch actionIdentifier {
        case NotificationAction.addToDeck:
            return payload.normalizedLemma == nil ? nil : .addToDeck(payload)
        case NotificationAction.ignoreWord:
            return payload.normalizedLemma == nil ? nil : .ignoreWord(payload)
        case UNNotificationDefaultActionIdentifier,
             NotificationAction.reviewNow, NotificationAction.revealWord, NotificationAction.readArticle:
            return appRoute(from: userInfo, payload: payload).map(NotificationOutcome.route)
        default:
            return nil
        }
    }

    private static func appRoute(from userInfo: [AnyHashable: Any], payload: NotificationTriagePayload) -> AppRoute? {
        switch userInfo["route"] as? String {
        case Self.routeReviewSession:
            return .reviewSession
        case Self.routePromptCard:
            guard let lemma = payload.normalizedLemma else { return nil }
            return .promptCard(lemma: lemma, definition: payload.definition)
        case Self.routeReadingTab:
            if let raw = userInfo["article_id"] as? String, let id = UUID(uuidString: raw) {
                return .article(id: id)
            }
            return .readingTab
        default:
            return nil
        }
    }

    /// Reminders resume weekly once the learner has been inactive this long.
    static let extendedInactivityDays = 11

    /// One reminder per day: a review reminder when cards are due that day,
    /// otherwise a new-word suggestion. Nothing on a day already reviewed.
    /// After extended inactivity only a weekly nudge remains.
    func buildReminderPlan(
        now: Date = Date(),
        lastInteractiveDate: Date?,
        reviewedInteractiveDays: Set<Date> = [],
        dueReviewDates: [Date] = [],
        cadence: ReminderCadence = ReminderCadence(),
        horizonDays: Int = 14,
        calendar: Calendar = .current
    ) -> [ReminderRequestPlan] {
        let startOfToday = calendar.startOfDay(for: now)
        let lastInteractiveDay = lastInteractiveDate.map { calendar.startOfDay(for: $0) } ?? startOfToday
        let sortedDue = dueReviewDates.sorted()

        var plans: [ReminderRequestPlan] = []
        for dayOffset in 0..<max(0, horizonDays) {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { continue }

            let inactiveDay = inactiveDayCount(for: day, lastInteractiveDay: lastInteractiveDay, calendar: calendar)
            if inactiveDay >= Self.extendedInactivityDays, (inactiveDay - Self.extendedInactivityDays) % 7 != 0 {
                continue
            }
            if reviewedInteractiveDays.contains(day) { continue }

            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = cadence.deliveryHour
            components.minute = 0
            components.second = 0
            guard let fireDate = calendar.date(from: components), fireDate > now else { continue }

            let dueCount = sortedDue.prefix { $0 < nextDay }.count
            plans.append(
                ReminderRequestPlan(
                    identifier: String(
                        format: "%@%04d%02d%02d_%02d00",
                        Self.reminderIdentifierPrefix,
                        components.year ?? 0, components.month ?? 0, components.day ?? 0, cadence.deliveryHour
                    ),
                    dateComponents: components,
                    deliveryKind: dueCount > 0 ? .reviewReminder : .suggestion,
                    dueCount: dueCount
                )
            )
        }
        return plans
    }

    @MainActor
    func latestInteractiveReviewDate(userId: String, modelContext: ModelContext) -> Date? {
        let descriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { event in
                event.userId == userId
            },
            sortBy: [SortDescriptor(\ReviewEvent.reviewDate, order: .reverse)]
        )
        let events = (try? modelContext.fetch(descriptor)) ?? []
        return events.first(where: { event in
            isInteractiveReviewEvent(event)
        })?.reviewDate
    }

    @MainActor
    func interactiveReviewDates(userId: String, modelContext: ModelContext) -> [Date] {
        let descriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { event in
                event.userId == userId
            }
        )
        let events = (try? modelContext.fetch(descriptor)) ?? []
        return events
            .filter(isInteractiveReviewEvent)
            .map(\.reviewDate)
    }

    @MainActor
    func dueReviewDates(userId: String, modelContext: ModelContext) -> [Date] {
        let descriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userId == userId }
        )
        let states = (try? modelContext.fetch(descriptor)) ?? []
        return states.filter { $0.status != .ignored }.compactMap(\.nextReviewDate)
    }

    private func inactiveDayCount(
        for scheduleDay: Date,
        lastInteractiveDay: Date,
        calendar: Calendar
    ) -> Int {
        let components = calendar.dateComponents([.day], from: lastInteractiveDay, to: scheduleDay)
        return max(0, components.day ?? 0)
    }

    @MainActor
    private func suggestionPayloadByPlanIdentifier(
        plans: [ReminderRequestPlan],
        modelContext: ModelContext,
        calendar: Calendar
    ) -> [String: LexicalTargetCandidate] {
        let suggestionPlans = plans
            .filter { $0.deliveryKind == .suggestion }
            .sorted { lhs, rhs in
                let lhsDate = reminderFireDate(for: lhs, calendar: calendar) ?? Date.distantFuture
                let rhsDate = reminderFireDate(for: rhs, calendar: calendar) ?? Date.distantFuture
                if lhsDate != rhsDate { return lhsDate < rhsDate }
                return lhs.identifier < rhs.identifier
            }

        guard !suggestionPlans.isEmpty else { return [:] }

        let targetingService = LexicalTargetingService()
        let candidates = targetingService.newWordSuggestionCandidates(
            modelContext: modelContext,
            limit: max(suggestionPlans.count * 3, 12),
            excludedLemmas: []
        )
        guard !candidates.isEmpty else { return [:] }

        var plansByDay: [Date: [ReminderRequestPlan]] = [:]
        for plan in suggestionPlans {
            guard let fireDate = reminderFireDate(for: plan, calendar: calendar) else { continue }
            let day = calendar.startOfDay(for: fireDate)
            plansByDay[day, default: []].append(plan)
        }

        let sortedDays = plansByDay.keys.sorted()
        var assigned: [String: LexicalTargetCandidate] = [:]
        for day in sortedDays {
            guard var dayPlans = plansByDay[day] else { continue }
            dayPlans.sort { $0.identifier < $1.identifier }

            var usedToday = Set<String>()
            for plan in dayPlans {
                let preferred = candidates.first { !usedToday.contains($0.lemma) }
                let fallback = candidates.first
                guard let chosen = preferred ?? fallback else { continue }
                assigned[plan.identifier] = chosen
                usedToday.insert(chosen.lemma)
            }
        }

        return assigned
    }

    private func scheduleReminderPlans(
        _ plans: [ReminderRequestPlan],
        suggestionPayloadByIdentifier: [String: LexicalTargetCandidate],
        dailyGoal: Int
    ) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { [plans, suggestionPayloadByIdentifier] requests in
            let existingAppReminderIDs = requests
                .filter { Self.isAppOwnedRequest($0) && !$0.identifier.hasPrefix(Self.articleReadyIdentifierPrefix) }
                .map(\.identifier)

            if !existingAppReminderIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: existingAppReminderIDs)
                center.removeDeliveredNotifications(withIdentifiers: existingAppReminderIDs)
            }

            for plan in plans {
                let content = UNMutableNotificationContent()
                content.sound = .default

                switch plan.deliveryKind {
                case .reviewReminder:
                    let target = min(plan.dueCount, max(1, dailyGoal))
                    content.title = String(localized: "Time to practice", bundle: .lexicalCore)
                    content.body = plan.dueCount == 1
                        ? String(localized: "1 card is due. A quick review keeps it fresh.", bundle: .lexicalCore)
                        : String(localized: "\(plan.dueCount) cards are due. Review \(target) to meet today's goal.", bundle: .lexicalCore)
                    content.categoryIdentifier = Self.reminderCategoryIdentifier
                    content.userInfo = [
                        "route": Self.routeReviewSession,
                        "reminder_id": plan.identifier
                    ]

                case .suggestion:
                    guard let payload = suggestionPayloadByIdentifier[plan.identifier] else {
                        continue
                    }

                    let trimmedDefinition = payload.definition?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let titleLemma = payload.lemma.capitalized

                    content.title = String(localized: "New word suggestion", bundle: .lexicalCore)
                    content.body = trimmedDefinition.isEmpty
                        ? String(localized: "Try \(titleLemma) now.", bundle: .lexicalCore)
                        : "\(titleLemma): \(trimmedDefinition)"
                    content.categoryIdentifier = Self.suggestionCategoryIdentifier

                    var userInfo: [String: Any] = [
                        "route": Self.routePromptCard,
                        "lemma": payload.lemma,
                        "reminder_id": plan.identifier
                    ]
                    if !trimmedDefinition.isEmpty {
                        userInfo["definition"] = trimmedDefinition
                    }
                    if let rank = payload.rank {
                        userInfo["rank"] = rank
                    }
                    content.userInfo = userInfo
                }

                let trigger = UNCalendarNotificationTrigger(dateMatching: plan.dateComponents, repeats: false)
                let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
                center.add(request) { error in
                    if let error {
                        print("BanditScheduler: failed to schedule reminder \(plan.identifier): \(error)")
                    }
                }
            }
        }
    }

    private func authorizationAllowsDelivery(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional
    }

    private func isInteractiveReviewEvent(_ event: ReviewEvent) -> Bool {
        ReviewEvent.isInteractiveReviewState(event.reviewState) &&
        !ReviewEvent.isImplicitExposureState(event.reviewState)
    }

    private func normalizedDaySet(from dates: [Date], calendar: Calendar) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }

    private func reminderFireDate(
        for plan: ReminderRequestPlan,
        calendar: Calendar
    ) -> Date? {
        calendar.date(from: plan.dateComponents)
    }

    private static func isAppOwnedRequest(_ request: UNNotificationRequest) -> Bool {
        foregroundSuppressedCategories.contains(request.content.categoryIdentifier)
            || request.identifier.hasPrefix(reminderIdentifierPrefix)
            || request.identifier.hasPrefix(articleReadyIdentifierPrefix)
    }
}
