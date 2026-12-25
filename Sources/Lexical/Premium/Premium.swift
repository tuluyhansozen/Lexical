import Observation
import StoreKit

/// Knows whether the learner has a Premium subscription. Apple keeps the
/// record, so this only asks the App Store and saves nothing.
@Observable
final class Premium {
    static let productIDs = [
        "com.tuluyhansozen.lexical.premium.yearly",
        "com.tuluyhansozen.lexical.premium.monthly"
    ]

    private(set) var isActive: Bool
    /// The purchase as Apple signed it, which the server checks for itself.
    @ObservationIgnored private(set) var proof: String?
    /// Set by automated tests, which then don't ask the App Store.
    @ObservationIgnored private let fixedValue: Bool?
    @ObservationIgnored private var refreshCount = 0

    init(fixedValue: Bool? = nil) {
        self.fixedValue = fixedValue
        isActive = fixedValue ?? false
    }

    /// Keeps `isActive` up to date for as long as the app runs. Purchases,
    /// renewals and refunds arrive here, also when made on another device.
    func followChanges() async {
        if fixedValue != nil { return }
        // At the same time, because a purchase between asking and listening
        // would go unnoticed.
        async let _ = refresh()
        async let _ = followStatuses()
        for await update in Transaction.updates {
            if case .verified(let transaction) = update {
                await transaction.finish()
            }
            await refresh()
        }
    }

    /// On iOS 27.3 a purchase made in the app doesn't reach
    /// `Transaction.updates`, but it does change the subscription's status.
    private func followStatuses() async {
        for await _ in Product.SubscriptionInfo.Status.updates {
            await refresh()
        }
    }

    /// Needed when the app becomes active, because nothing announces the end
    /// of a subscription.
    func refresh() async {
        if fixedValue != nil { return }
        refreshCount += 1
        let number = refreshCount
        var newProof: String?
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               Self.productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                newProof = entitlement.jwsRepresentation
            }
        }
        // A later question can be answered first, and its answer is newer.
        guard number == refreshCount else { return }
        proof = newProof
        isActive = newProof != nil
    }

    /// Asks for the Apple Account's password, so only call it when the learner
    /// chooses to restore.
    func restore() async throws {
        try await AppStore.sync()
        await refresh()
    }
}
