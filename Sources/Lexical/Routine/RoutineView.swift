import LexicalCore
import SwiftUI

struct RoutineView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var routine: Routine

    init(store: LearningStore) {
        _routine = State(initialValue: Routine(store: store))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.paper).ignoresSafeArea()
                switch routine.step {
                case .review:
                    ReviewStep(routine: routine)
                case .learn:
                    LearnStep(routine: routine)
                case .practice:
                    PracticeStep(routine: routine)
                case .finish:
                    FinishView { dismiss() }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if routine.step != .finish {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: routine.step) { _, step in step == .finish }
    }

    private var title: LocalizedStringKey {
        switch routine.step {
        case .review: "Review"
        case .learn: "New Words"
        case .practice: "Practice"
        case .finish: ""
        }
    }
}
