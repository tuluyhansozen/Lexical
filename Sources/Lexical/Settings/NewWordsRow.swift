import LexicalCore
import SwiftUI

/// New words per day: a choice with Premium, a fixed number without it.
struct NewWordsRow: View {
    @Environment(LearningStore.self) private var store
    @State private var isOfferOpen = false

    var body: some View {
        if store.isPremium {
            NavigationLink {
                NewWordsChoice()
            } label: {
                LabeledContent("New words per day") {
                    Text(store.newWordsPerDay, format: .number)
                }
            }
        } else {
            Button {
                isOfferOpen = true
            } label: {
                LabeledContent("New words per day") {
                    Label {
                        Text(store.newWordsPerDay, format: .number)
                    } icon: {
                        Image(systemName: "lock.fill")
                            .accessibilityLabel("More with Premium")
                    }
                }
            }
            .tint(Color(.ink))
            .sheet(isPresented: $isOfferOpen) { PremiumView() }
        }
    }
}
