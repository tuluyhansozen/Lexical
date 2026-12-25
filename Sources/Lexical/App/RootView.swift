import LexicalCore
import SwiftUI

struct RootView: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @Environment(Premium.self) private var premium
    @Environment(\.scenePhase) private var scenePhase
    @State private var isRoutineOpen = false

    var body: some View {
        ZStack {
            if store.hasLearner {
                MainTabs(isRoutineOpen: $isRoutineOpen)
            } else {
                WelcomeView(onFinish: start)
            }
        }
        .fullScreenCover(isPresented: $isRoutineOpen) {
            RoutineView(store: store)
                .handlesSaveErrors()
        }
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            store.refreshDay()
            Task { await premium.refresh() }
        }
        .onChange(of: premium.isActive, initial: true) {
            store.isPremium = premium.isActive
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            store.refreshDay()
        }
        .task {
            // Reminders are not part of an iPhone backup, so set it again.
            await Reminder.schedule(minute: store.reminderMinute)
        }
    }

    /// Opens the first word right after the level check.
    private func start(at rank: Int) {
        isRoutineOpen = saver.save { try store.setLevel(rank: rank) }
    }
}
