import LexicalCore
import SwiftUI

/// The word family of the week as a matrix. With Premium all other families
/// are listed below it, and without it a button leads to the offer.
struct ExploreView: View {
    @Environment(LearningStore.self) private var store
    @State private var isOfferOpen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let family = store.familyOfTheWeek {
                        WordMatrix(family: family)
                        if !store.isPremium, let day = store.nextFamilyDay {
                            Text("The next family opens on \(day, format: .dateTime.weekday(.wide).day().month(.wide)).")
                                .font(.footnote)
                                .foregroundStyle(Color(.softInk))
                        }
                    }
                    if store.isPremium {
                        otherFamilies
                    } else {
                        SecondaryButton("Get All Families with Premium") { isOfferOpen = true }
                            .accessibilityIdentifier("premium-offer")
                    }
                }
                .padding()
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(.paper))
            .navigationTitle("Word Matrix")
            .navigationDestination(for: WordFamily.self) { FamilyView(family: $0) }
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .sheet(isPresented: $isOfferOpen) { PremiumView() }
        }
    }

    @ViewBuilder private var otherFamilies: some View {
        Text("All Families")
            .font(.headline)
            .foregroundStyle(Color(.ink))
            .accessibilityAddTraits(.isHeader)
        LazyVStack(spacing: 0) {
            ForEach(store.catalog.families.filter { $0 != store.familyOfTheWeek }) { family in
                VStack(spacing: 0) {
                    NavigationLink(value: family) {
                        FamilyRow(family: family)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("open-family")
                    Divider()
                }
            }
        }
        .padding(.horizontal, 20)
        .background(Color(.card), in: .rect(cornerRadius: 24))
    }
}
