import LexicalCore
import SwiftUI

struct TodayView: View {
    @Environment(LearningStore.self) private var store
    @Binding var isRoutineOpen: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if store.hasWorkToday {
                        TodayPlan { isRoutineOpen = true }
                    } else {
                        DayDone()
                    }
                }
                .padding()
            }
            .background(Color(.paper))
            .navigationTitle("Today")
            .toolbar {
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
    }
}
