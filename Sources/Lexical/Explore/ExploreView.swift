import LexicalCore
import SwiftUI

/// All word families. Without Premium one is open each week, and the others
/// can be seen but not opened.
struct ExploreView: View {
    @Environment(LearningStore.self) private var store
    @State private var isOfferOpen = false

    var body: some View {
        NavigationStack {
            List {
                if store.isPremium {
                    ForEach(store.catalog.families, content: openRow)
                } else {
                    if let family = store.familyOfTheWeek {
                        Section {
                            openRow(family)
                        } header: {
                            Text("Open This Week")
                        } footer: {
                            if let day = store.nextFamilyDay {
                                Text("The next family opens on \(day, format: .dateTime.weekday(.wide).day().month(.wide)).")
                                    .foregroundStyle(Color(.softInk))
                            }
                        }
                    }
                    Section("With Premium") {
                        ForEach(store.catalog.families.filter { !store.isOpen($0) }, content: lockedRow)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(.paper))
            .navigationTitle("Explore")
            .navigationDestination(for: WordFamily.self) { FamilyView(family: $0) }
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .sheet(isPresented: $isOfferOpen) { PremiumView() }
        }
    }

    private func openRow(_ family: WordFamily) -> some View {
        NavigationLink(value: family) {
            FamilyRow(family: family, isLocked: false)
        }
        .listRowBackground(Color(.card))
        .accessibilityIdentifier("open-family")
    }

    private func lockedRow(_ family: WordFamily) -> some View {
        Button {
            isOfferOpen = true
        } label: {
            FamilyRow(family: family, isLocked: true)
        }
        .listRowBackground(Color(.card))
        .accessibilityIdentifier("locked-family")
    }
}
