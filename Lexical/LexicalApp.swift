import SwiftUI
import SwiftData
import LexicalCore
#if canImport(UIKit)
import UIKit
import UserNotifications
#endif

/// Single source of truth for UserDefaults keys also bound via @AppStorage in views.
enum AppSettingsKeys {
    static let notificationsEnabled = "notificationsEnabled"
}

extension UserDefaults {
    var lexicalNotificationsEnabled: Bool {
        object(forKey: AppSettingsKeys.notificationsEnabled) as? Bool ?? true
    }
}

#if canImport(UIKit)
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Only this process consumes widget grades, so any still claimed at
        // launch belong to a run that died mid-apply; event IDs keep the retry idempotent.
        PendingReviewCommandStore.appGroup()?.requeueInFlight()
        _ = BanditScheduler.shared
        BanditScheduler.shared.syncOutOfAppReminderNotifications(notificationsEnabled: UserDefaults.standard.lexicalNotificationsEnabled)
        // CloudKit push-driven fetches need remote notifications registered;
        // foreground/manual sync remains the fallback, not the primary path.
        application.registerForRemoteNotifications()
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        BanditScheduler.shared.syncOutOfAppReminderNotifications(notificationsEnabled: UserDefaults.standard.lexicalNotificationsEnabled)
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        BanditScheduler.shared.syncOutOfAppReminderNotifications(notificationsEnabled: UserDefaults.standard.lexicalNotificationsEnabled)
    }

    // Suppress app-owned reminder/ready notifications while foregrounded.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let category = notification.request.content.categoryIdentifier
        if BanditScheduler.foregroundSuppressedCategories.contains(category) {
            completionHandler([])
            return
        }
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Deck actions write through SwiftData on the main actor; routes are
        // staged for AppRouter. The delegate was set synchronously at launch
        // so a cold-start action tap reaches this method.
        Task { @MainActor in
            BanditScheduler.shared.handleNotificationResponse(response)
            completionHandler()
        }
    }
}
#endif

@main
struct LexicalApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif
    @StateObject private var banditScheduler = BanditScheduler.shared

    init() {
        AppPreferences.shared.migrateLegacyValuesIfNeeded()
        E2ETestLaunchConfigurator.configureIfNeeded()
    }

    @State private var storeLoadState = Persistence.storeLoadState

    var body: some Scene {
        WindowGroup {
            switch storeLoadState {
            case .ready(let container):
                RootView()
                    .environmentObject(banditScheduler)
                    .modelContainer(container)
            case .failed(let failure):
                StorageRecoveryView(failure: failure) {
                    storeLoadState = Persistence.storeLoadState
                }
            }
        }
    }
}

private struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var didRunBootstrapTasks = false
    @State private var didScheduleDeferredCloudSync = false
    @ObservedObject private var seedBootstrap = VocabularySeeder.bootstrap
    @AppStorage(OnboardingStorageKeys.completed) private var hasCompletedOnboarding = false

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                ContentView()
            } else {
                OnboardingFlowView {
                    hasCompletedOnboarding = true
                }
            }
        }
            .task {
                guard !didRunBootstrapTasks else { return }
                didRunBootstrapTasks = true

                if E2ETestLaunchConfigurator.shouldSkipBootstrapTasks {
                    return
                }

                let premiumProductIDs = SubscriptionEntitlementService.configuredProductIDs()
                _ = await SubscriptionEntitlementService.shared.bootstrap(
                    modelContainer: Persistence.sharedModelContainer,
                    productIDs: premiumProductIDs
                )

                // Use new VocabularySeeder for 5000-entry seed_data.json
                await VocabularySeeder.shared.seed(modelContainer: Persistence.sharedModelContainer)
                SeedLexemeIndex.prewarm()

                repairAcquisitionSummary()
                await consumeWidgetCommandsAndRefreshSnapshot()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard didRunBootstrapTasks else { return }
                if newPhase == .active {
                    Task { await consumeWidgetCommandsAndRefreshSnapshot() }
                }
                // The launch sync alone left edits waiting for the next cold
                // start: push them when leaving, pull remote ones on return.
                guard didScheduleDeferredCloudSync, newPhase != .inactive else { return }
                syncCloudInBackground()
            }
            .task(id: didRunBootstrapTasks) {
                guard didRunBootstrapTasks else { return }
                guard !E2ETestLaunchConfigurator.shouldSkipBootstrapTasks else { return }
                guard !didScheduleDeferredCloudSync else { return }
                didScheduleDeferredCloudSync = true

                Task.detached(priority: .utility) {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    let report = await CloudKitSyncManager.shared.start()
                    print("CloudKit sync: \(report.message)")
                    // Replayed remote events may add acquisitions the write path never saw.
                    if report.success { await MainActor.run { repairAcquisitionSummary() } }
                }
            }
            .overlay(alignment: .bottom) {
                bootstrapBanner
            }
    }

    @ViewBuilder
    private var bootstrapBanner: some View {
        switch seedBootstrap.state {
        case .preparing:
            bootstrapLabel(String(localized: "Preparing vocabulary…"), progress: nil)
        case .importing(let progress):
            bootstrapLabel(String(localized: "Importing vocabulary…"), progress: progress)
        case .failed(let message):
            bootstrapLabel(message, progress: nil)
        case .idle, .ready:
            EmptyView()
        }
    }

    private func bootstrapLabel(_ text: String, progress: Double?) -> some View {
        HStack(spacing: 12) {
            if let progress {
                ProgressView(value: progress)
                    .frame(maxWidth: 120)
            } else {
                ProgressView()
            }
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.thinMaterial, in: Capsule())
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(text))
    }

    @MainActor
    private func repairAcquisitionSummary() {
        let modelContext = Persistence.sharedModelContainer.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: modelContext).userId
        do {
            try AcquisitionSummaryCache.shared.repair(userId: userId, modelContext: modelContext)
        } catch {
            print("Acquisition summary repair failed (\(type(of: error)))")
        }
    }

    @MainActor
    private func consumeWidgetCommandsAndRefreshSnapshot() async {
        let modelContext = Persistence.sharedModelContainer.mainContext
        _ = await PendingReviewCommandConsumer.consumeAll(modelContext: modelContext)
        WidgetSnapshotService.refreshSharedSnapshot(modelContext: modelContext)
    }

    /// Runs one manual sync, holding a background-task assertion so a push
    /// started on the way out can finish before suspension.
    private func syncCloudInBackground() {
        #if canImport(UIKit)
        var taskID = UIBackgroundTaskIdentifier.invalid
        taskID = UIApplication.shared.beginBackgroundTask(withName: "CloudSync") {
            UIApplication.shared.endBackgroundTask(taskID)
        }
        Task.detached(priority: .utility) {
            let report = await CloudKitSyncManager.shared.syncNow()
            print("CloudKit sync: \(report.message)")
            await MainActor.run { UIApplication.shared.endBackgroundTask(taskID) }
        }
        #endif
    }
}
