import StoreKit
import SwiftUI

/// Buying, restoring and managing Premium in Settings.
struct PremiumSection: View {
    @Environment(Premium.self) private var premium
    @State private var isOfferOpen = false
    @State private var isManaging = false
    @State private var isRestoring = false
    @State private var restoreResult: RestoreResult?

    var body: some View {
        Section {
            if premium.isActive {
                LabeledContent("Premium", value: "Active")
                Button("Manage Subscription") { isManaging = true }
                    .manageSubscriptionsSheet(isPresented: $isManaging)
            } else {
                Button("Get Premium") { isOfferOpen = true }
                    .sheet(isPresented: $isOfferOpen) { PremiumView() }
                Button("Restore Purchases") {
                    Task { await restore() }
                }
                .disabled(isRestoring)
            }
        } footer: {
            if let restoreResult, !premium.isActive {
                Text(restoreResult.message)
                    .foregroundStyle(Color(.softInk))
            }
        }
    }

    private func restore() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await premium.restore()
            restoreResult = .nothingFound
        } catch StoreKitError.userCancelled {
            restoreResult = nil
        } catch {
            restoreResult = .failed
        }
    }
}

private enum RestoreResult {
    case nothingFound, failed

    var message: LocalizedStringKey {
        switch self {
        case .nothingFound: "No Premium subscription was found for your Apple Account."
        case .failed: "The App Store can't be reached. Check your connection, then try again."
        }
    }
}
