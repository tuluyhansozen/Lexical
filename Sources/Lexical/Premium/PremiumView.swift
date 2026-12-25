import LexicalCore
import StoreKit
import SwiftUI

/// Shows what Premium adds and sells it. Apple's own view brings the prices,
/// the purchase and restoring an earlier one.
struct PremiumView: View {
    @Environment(Premium.self) private var premium
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: Premium.productIDs) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Learn more words with Premium")
                    .font(.system(.title, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                PremiumBenefit(
                    title: "Every word family",
                    detail: "Open them all, not just one a week.",
                    systemImage: "point.3.connected.trianglepath.dotted"
                )
                PremiumBenefit(
                    title: "Up to \(Limits.premiumNewWordsChoices.max() ?? 0) new words a day",
                    detail: "Choose the number that fits your time.",
                    systemImage: "sparkles"
                )
                Text("If you stop, you keep every word you've added.")
                    .foregroundStyle(Color(.softInk))
            }
            .foregroundStyle(Color(.ink))
            // Without this the store shortens the text to save height.
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .containerBackground(Color(.paper), for: .subscriptionStoreFullHeight)
        }
        .subscriptionStoreControlStyle(.prominentPicker)
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .cancellation)
        .tint(Color(.buttonFill))
        .onChange(of: premium.isActive) {
            if premium.isActive { dismiss() }
        }
    }
}
