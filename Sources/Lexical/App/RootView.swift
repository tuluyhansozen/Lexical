import LexicalCore
import SwiftUI

struct RootView: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @Environment(Premium.self) private var premium
    @Environment(\.scenePhase) private var scenePhase
    /// The routine that is open, if any.
    @State private var routine: Routine?

    var body: some View {
        ZStack {
            if store.hasLearner {
                MainTabs(startRoutine: openRoutine)
            } else {
                WelcomeView(onFinish: start)
            }
        }
        .fullScreenCover(item: $routine) { routine in
            RoutineView(routine: routine)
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
        .task(id: store.reminderMinute) {
            // Runs at launch too, because reminders are not part of an iPhone backup.
            await Reminder.schedule(minute: store.reminderMinute)
        }
    }

    /// Opens the first word right after the learner's first choices.
    private func start(at rank: Int, interests: Set<Interest>) {
        let isSaved = saver.save {
            try store.setLevel(rank: rank)
            try store.setInterests(interests)
        }
        if isSaved { openRoutine() }
    }

    private func openRoutine() {
        routine = Routine(store: store)
    }
}
