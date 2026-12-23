import SwiftUI
import SwiftData
import UserNotifications
import LexicalCore

/// Settings screen with native iOS controls and semantic token usage.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var interestProfiles: [InterestProfile]

    @AppStorage(AppPreferences.dailyGoalKey, store: AppPreferences.sharedDefaults)
    private var dailyGoal: Int = AppPreferences.fallbackDailyGoal
    @AppStorage(AppPreferences.appearanceKey, store: AppPreferences.sharedDefaults)
    private var appearanceRaw: String = AppearancePreference.system.rawValue
    @AppStorage("notificationsEnabled") private var notificationsEnabled: Bool = true
    @AppStorage(ReminderCadence.quietHoursStartKey) private var quietHoursStart = ReminderCadence().quietHoursStart
    @AppStorage(ReminderCadence.quietHoursEndKey) private var quietHoursEnd = ReminderCadence().quietHoursEnd
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @AppStorage("userName") private var userName: String = String(localized: "Learner")
    @AppStorage(OnboardingStorageKeys.completed) private var hasCompletedOnboarding = false
    @AppStorage(OnboardingStorageKeys.currentStep) private var onboardingStep = 0

    @State private var restorePurchasesMessage: String?
    @State private var isConfirmingOnboardingReplay = false
    @State private var cloudSyncStatus: CloudSyncStatus?
    @StateObject private var accountSession = SettingsView.makeAccountSession()
    @State private var isRestoringPurchases = false
    @State private var showingPremiumOffer = false

    private static let minimumDailyGoal = AppPreferences.dailyGoalRange.lowerBound
    private static let maximumDailyGoal = AppPreferences.dailyGoalRange.upperBound
    private static let isServiceConfigured = (try? ArticleServiceConfiguration.production()) != nil

    private static func makeAccountSession() -> AccountSession {
        let store = KeychainBackendSessionStore()
        let api = (try? ArticleServiceConfiguration.production()).map { HTTPArticleBackendAPI(configuration: $0) }
        return AccountSession(sessionStore: store, api: api)
    }

    private var appearance: Binding<AppearancePreference> {
        Binding(
            get: { AppearancePreference(rawValue: appearanceRaw) ?? .system },
            set: { appearanceRaw = $0.rawValue }
        )
    }

    private var profile: InterestProfile? {
        interestProfiles.first
    }

    private var displayName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Learner") : trimmed
    }

    var body: some View {
        ZStack {
            Color.uiBackground.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: LayoutTokens.spacing24) {
                    headerView

                    sectionHeader("Personal")
                    profileCard

                    sectionHeader("Preferences")
                    appearanceCard
                    dailyGoalCard
                    personalizationCard
                    notificationsCard
                    widgetsCard
                    acquiredWordsCard

                    sectionHeader("Account")
                    accountCard
                    acknowledgementsCard

                    premiumButton
                        .padding(.top, LayoutTokens.spacing8)

                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, LayoutTokens.spacing16)
                .padding(.top, LayoutTokens.spacing16)
                .adaptiveWidth()
            }
            .scrollIndicators(.hidden)
        }
        .task {
            ensureInterestProfileExists()
            dailyGoal = clampedDailyGoal(dailyGoal)
            authorizationStatus = await BanditScheduler.shared.notificationAuthorizationStatus()
            await refreshCloudSyncStatus()
        }
        // Returning from the system Settings app must reflect a changed permission.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { @MainActor in authorizationStatus = await BanditScheduler.shared.notificationAuthorizationStatus() }
        }
        .onChange(of: notificationsEnabled) { _, isEnabled in
            Task { @MainActor in
                await handleNotificationToggleChange(isEnabled)
            }
        }
        .onChange(of: quietHoursStart) { _, _ in resyncReminders() }
        .onChange(of: quietHoursEnd) { _, _ in resyncReminders() }
        .alert(
            "Restore Purchases",
            isPresented: Binding(
                get: { restorePurchasesMessage != nil },
                set: { presented in
                    if !presented {
                        restorePurchasesMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(restorePurchasesMessage ?? "")
        }
        .sheet(isPresented: $showingPremiumOffer) {
            PremiumOfferView(
                productIDs: SubscriptionEntitlementService.configuredProductIDs()
            )
        }
        .navigationDestination(for: SettingsDestination.self) { destination in
            switch destination {
            case .interests:
                if let profile {
                    ManageInterestsView(profile: profile)
                } else {
                    ContentUnavailableView("Interests are still loading", systemImage: "heart")
                }
            case .widgets:
                WidgetHelpView()
            case .library:
                VocabularyLibraryView()
            case .acknowledgements:
                AcknowledgementsView()
            }
        }
    }

    @MainActor
    private func refreshCloudSyncStatus() async {
        let report = await CloudKitSyncManager.shared.validateRuntimeEnvironment()
        cloudSyncStatus = CloudSyncStatus.resolve(report: report, lastSummary: nil, isSyncing: false)
    }

    private var headerView: some View {
        HStack {
            Text("Profile")
                .font(.screenTitle)
                .foregroundStyle(Color.uiTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .textCase(.uppercase)
            .font(.metricLabel)
            .tracking(Font.sectionHeaderTracking)
            .foregroundStyle(Color.uiTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileCard: some View {
        VStack(spacing: LayoutTokens.spacing8) {
            ZStack {
                Circle()
                    .fill(Color.uiAccentDeep.opacity(0.15))
                    .frame(width: 62, height: 62)
                Circle()
                    .stroke(Color.uiAccentDeep, lineWidth: 1.5)
                    .frame(width: 62, height: 62)
                Text(String(displayName.prefix(1)).uppercased())
                    .scaledSystemFont(size: 28, weight: .bold, design: .serif, relativeTo: .title)
                    .foregroundStyle(Color.uiAccentDeep)
            }

            Text(displayName)
                .font(.cardTitle)
                .tracking(Font.screenTitleTracking)
                .foregroundStyle(Color.uiTextPrimary)

            Text("Local profile")
                .font(.system(.caption, design: .default))
                .tracking(Font.screenTitleTracking)
                .foregroundStyle(Color.uiTextSecondary)
                .accessibilityIdentifier("settings.profileKind")
        }
        .frame(maxWidth: .infinity)
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            Label("Appearance", systemImage: "sun.max")
                .font(.sectionTitle)
                .foregroundStyle(Color.uiTextPrimary)

            AppearancePicker(selection: appearance)
        }
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var dailyGoalCard: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            HStack {
                Label("Daily Goal", systemImage: "target")
                    .font(.sectionTitle)
                    .foregroundStyle(Color.uiTextPrimary)

                Spacer(minLength: 0)

                Text("\(dailyGoal)/day")
                    .font(.display(.subheadline, weight: .semibold))
                    .foregroundStyle(Color.uiAccentPrimary)
            }

            Text("Set how many words you want to practice each day")
                .font(.captionText)
                .foregroundStyle(Color.uiTextSecondary)

            Stepper(value: $dailyGoal, in: Self.minimumDailyGoal...Self.maximumDailyGoal) {
                Text("Adjust goal")
                    .font(.ui(.body, weight: .regular))
                    .foregroundStyle(Color.uiTextSecondary)
            }
            .tint(Color.uiAccentPrimary)
            .accessibilityValue("\(dailyGoal) words per day")

            Slider(
                value: Binding(
                    get: { Double(dailyGoal) },
                    set: { dailyGoal = clampedDailyGoal(Int($0.rounded())) }
                ),
                in: Double(Self.minimumDailyGoal)...Double(Self.maximumDailyGoal),
                step: 1
            )
            .tint(Color.uiAccentPrimary)
            .accessibilityLabel("Daily goal")
            .accessibilityValue("\(dailyGoal) words per day")
        }
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var personalizationCard: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            Text("Personalization")
                .font(.sectionTitle)
                .foregroundStyle(Color.uiTextPrimary)

            if let profile {
                NavigationLink(value: SettingsDestination.interests) {
                    HStack(spacing: LayoutTokens.spacing8) {
                        Label("Interests", systemImage: "heart")
                            .font(.ui(.body, weight: .semibold))
                            .foregroundStyle(Color.uiTextPrimary)

                        Spacer(minLength: 0)

                        Text("\(profile.selectedTags.count) selected")
                            .font(.captionText)
                            .foregroundStyle(Color.uiTextSecondary)

                        Image(systemName: "chevron.right")
                            .font(.ui(.caption, weight: .semibold))
                            .foregroundStyle(Color.uiTextSecondary)
                    }
                    .frame(minHeight: AppButtonTokens.minimumHitTarget)
                    // The whole row is the target, not just the text and chevron.
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens interest preferences")
                .accessibilityIdentifier(SettingsDestination.interests.accessibilityIdentifier)
            } else {
                Text("Loading interests")
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
            }
        }
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var notificationToggleState: NotificationToggleState {
        NotificationToggleState(preferenceEnabled: notificationsEnabled, authorizationStatus: authorizationStatus)
    }

    private var notificationsCard: some View {
        let toggleState = notificationToggleState
        return VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            Text("Notifications")
                .font(.sectionTitle)
                .foregroundStyle(Color.uiTextPrimary)

            HStack(spacing: LayoutTokens.spacing8) {
                Label("Study Reminders", systemImage: "bell")
                    .font(.ui(.body, weight: .semibold))
                    .foregroundStyle(Color.uiTextPrimary)

                Spacer(minLength: 0)

                // The preference is kept, but the switch never looks on while
                // the system has denied delivery.
                Toggle("Study Reminders", isOn: Binding(
                    get: { toggleState.isOn },
                    set: { notificationsEnabled = $0 }
                ))
                .labelsHidden()
                .tint(Color.uiAccentPrimary)
                .accessibilityLabel("Study reminders")
                .accessibilityValue(toggleState.isOn ? Text("On") : Text("Off"))
                .accessibilityIdentifier("settings.notificationsToggle")
            }

            if toggleState.isDeniedBySystem {
                Text("Notifications are off in Settings")
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
                    .accessibilityIdentifier("settings.notificationsDenied")
                Button("Open Settings") {
                    if let url = Self.systemSettingsURL { openURL(url) }
                }
                .buttonStyle(.appSecondaryOutline)
                .accessibilityIdentifier("settings.openSystemSettings")
            } else if toggleState.isOn {
                quietHoursRow
            }
        }
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var quietHoursRow: some View {
        HStack(spacing: LayoutTokens.spacing8) {
            Text("Quiet hours")
                .font(.captionText)
                .foregroundStyle(Color.uiTextSecondary)
            Spacer(minLength: 0)
            hourPicker("Quiet hours start", selection: $quietHoursStart)
            Text("to")
                .font(.captionText)
                .foregroundStyle(Color.uiTextSecondary)
            hourPicker("Quiet hours end", selection: $quietHoursEnd)
        }
        .accessibilityElement(children: .contain)
    }

    private func hourPicker(_ label: LocalizedStringKey, selection: Binding<Int>) -> some View {
        Picker(label, selection: selection) {
            ForEach(0..<24, id: \.self) { hour in
                Text(Self.hourFormatter.string(from: Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now))
                    .tag(hour)
            }
        }
        .labelsHidden()
        .tint(Color.uiAccentPrimary)
        .accessibilityLabel(label)
    }

#if canImport(UIKit)
    private static let systemSettingsURL = URL(string: UIApplication.openSettingsURLString)
#else
    private static let systemSettingsURL: URL? = nil
#endif

    private static let hourFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("j")
        return formatter
    }()

    private var widgetsCard: some View {
        destinationCard(.widgets, subtitle: "How to add it and what it shows")
    }

    private var acquiredWordsCard: some View {
        destinationCard(.library, subtitle: "Search, review, remove, or restore words")
    }

    private var acknowledgementsCard: some View {
        destinationCard(.acknowledgements, subtitle: "Data sources and licenses")
    }

    private func destinationCard(_ destination: SettingsDestination, subtitle: LocalizedStringKey) -> some View {
        NavigationLink(value: destination) {
            HStack {
                VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                    Text(destination.title)
                        .font(.sectionTitle)
                        .foregroundStyle(Color.uiTextPrimary)

                    Text(subtitle)
                        .font(.captionText)
                        .foregroundStyle(Color.uiTextSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.uiTextSecondary)
            }
            .frame(minHeight: AppButtonTokens.minimumHitTarget)
            .padding(LayoutTokens.spacing20)
            .appCardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(destination.accessibilityIdentifier)
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            syncStatusRow
            ArticleAccountSection(accountSession: accountSession, isConfigured: Self.isServiceConfigured)
                .foregroundStyle(Color.uiTextSecondary)
            accountMenu
        }
        .padding(LayoutTokens.spacing20)
        .appCardSurface()
    }

    private var syncStatusRow: some View {
        HStack(spacing: LayoutTokens.spacing8) {
            Label("iCloud sync", systemImage: "icloud")
                .font(.ui(.body, weight: .semibold))
                .foregroundStyle(Color.uiTextPrimary)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(cloudSyncStatus?.title ?? String(localized: "Checking…"))
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
                if let detail = cloudSyncStatus?.detail {
                    Text(detail)
                        .font(.captionText)
                        .foregroundStyle(Color.uiTextTertiary)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.cloudSyncStatus")
    }

    private var accountMenu: some View {
        Menu {
            Button("Replay Onboarding") {
                isConfirmingOnboardingReplay = true
            }

            Button(isRestoringPurchases ? "Restoring..." as LocalizedStringKey : "Restore Purchases") {
                restorePurchases()
            }
            .disabled(isRestoringPurchases)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                    Text("More")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.uiTextPrimary)

                    Text("Replay onboarding or restore purchases")
                        .font(.captionText)
                        .foregroundStyle(Color.uiTextSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(Color.uiTextSecondary)
            }
            .frame(minHeight: AppButtonTokens.minimumHitTarget)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.accountMenu")
        // Replaying resets progress state; a stray menu tap must not do that.
        // An alert (not a confirmationDialog) so Cancel is always a visible button.
        .alert("Replay onboarding?", isPresented: $isConfirmingOnboardingReplay) {
            Button("Replay", role: .destructive) {
                onboardingStep = 0
                hasCompletedOnboarding = false
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your name, interests, and reading style will be asked again. Your vocabulary and progress are kept.")
        }
    }

    private var premiumButton: some View {
        Button {
            showingPremiumOffer = true
        } label: {
            HStack(spacing: LayoutTokens.spacing8) {
                Image(systemName: "plus.circle")
                Text("Get premium")
            }
        }
        .buttonStyle(.appSecondaryOutline)
    }

    private func ensureInterestProfileExists() {
        if interestProfiles.isEmpty {
            modelContext.insert(InterestProfile())
        }
    }

    private func clampedDailyGoal(_ raw: Int) -> Int {
        min(max(raw, Self.minimumDailyGoal), Self.maximumDailyGoal)
    }

    private func restorePurchases() {
        guard !isRestoringPurchases else { return }
        isRestoringPurchases = true

        Task { @MainActor in
            defer { isRestoringPurchases = false }
            do {
                let snapshot = try await SubscriptionEntitlementService.shared.restorePurchases(
                    modelContainer: Persistence.sharedModelContainer,
                    productIDs: SubscriptionEntitlementService.configuredProductIDs()
                )

                if snapshot.tier == .premium {
                    restorePurchasesMessage = String(localized: "Premium access restored successfully.")
                } else {
                    restorePurchasesMessage = String(localized: "No active premium subscription was found for this Apple ID.")
                }
            } catch {
                restorePurchasesMessage = String(localized: "Restore failed: \(error.localizedDescription)")
            }
        }
    }

    @MainActor
    private func handleNotificationToggleChange(_ isEnabled: Bool) async {
        let scheduler = BanditScheduler.shared
        if !isEnabled {
            scheduler.cancelAppOwnedNotifications()
            return
        }

        if await scheduler.notificationAuthorizationStatus() == .notDetermined {
            _ = await scheduler.requestNotificationAuthorization()
        }
        // A denied status keeps the preference but renders the switch off and
        // shows the recovery notice; nothing is scheduled until it is granted.
        authorizationStatus = await scheduler.notificationAuthorizationStatus()
        scheduler.syncOutOfAppReminderNotifications(notificationsEnabled: true)
    }

    private func resyncReminders() {
        guard notificationToggleState.isOn else { return }
        BanditScheduler.shared.syncOutOfAppReminderNotifications(notificationsEnabled: true)
    }
}

#Preview {
    SettingsView()
        .modelContainer(
            for: [
                UserWordState.self,
                ReviewEvent.self,
                LexemeDefinition.self,
                InterestProfile.self,
                MorphologicalRoot.self,
                UserProfile.self,
            ]
        )
}
