import LexicalCore
import SwiftUI

struct TodayView: View {
    @Environment(LearningStore.self) private var store
    let startRoutine: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if store.hasWorkToday {
                        TodayPlan(start: startRoutine)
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
