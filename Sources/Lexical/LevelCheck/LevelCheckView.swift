import LexicalCore
import SwiftUI

/// Asks which words the learner knows, then shows the words they'll start with.
struct LevelCheckView: View {
    @Environment(LearningStore.self) private var store
    let onFinish: (Int) -> Void
    @State private var check: LevelCheck?

    var body: some View {
        ZStack {
            Color(.paper).ignoresSafeArea()
            if let check {
                if let text = check.currentText {
                    LevelCheckQuestion(text: text, answeredCount: check.answeredCount, answer: answer)
                } else {
                    LevelCheckResult(rank: check.levelRank, onFinish: onFinish)
                }
            }
        }
        .onAppear {
            if check == nil { check = LevelCheck(catalog: store.catalog) }
        }
    }

    private func answer(knowsWord: Bool) {
        check?.answer(knowsWord: knowsWord)
    }
}
