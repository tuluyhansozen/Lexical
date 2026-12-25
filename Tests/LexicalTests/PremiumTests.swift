import Foundation
@preconcurrency import StoreKitTest
import Testing
@testable import Lexical

/// Buying, restoring and ending Premium in Apple's local test store.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(2)))
struct PremiumTests {
    private nonisolated static let yearly = "com.tuluyhansozen.lexical.premium.yearly"
    private nonisolated static let monthly = "com.tuluyhansozen.lexical.premium.monthly"

    private let store: SKTestSession

    init() throws {
        let project = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        store = try SKTestSession(contentsOf: project.appending(path: "Config/Premium.storekit"))
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
    }

    @Test(arguments: [PremiumTests.yearly, PremiumTests.monthly])
    func buyingEitherPlanStartsPremium(plan: String) async throws {
        let premium = Premium()
        await premium.refresh()
        #expect(!premium.isActive)

        _ = try await store.buyProduct(identifier: plan)
        await premium.refresh()
        #expect(premium.isActive)
    }

    @Test func aPurchaseArrivesWithoutAsking() async throws {
        let premium = Premium()
        let following = Task { await premium.followChanges() }
        defer { following.cancel() }
        _ = try await store.buyProduct(identifier: Self.monthly)
        try await wait { premium.isActive }
        #expect(premium.isActive)
    }

    @Test func restoringFindsAnEarlierPurchase() async throws {
        _ = try await store.buyProduct(identifier: Self.yearly)
        let newInstallation = Premium()
        try await newInstallation.restore()
        #expect(newInstallation.isActive)
    }

    @Test func restoringWithoutAPurchaseFindsNothing() async throws {
        let premium = Premium()
        try await premium.restore()
        #expect(!premium.isActive)
    }

    @Test func premiumEndsWhenTheSubscriptionExpires() async throws {
        let premium = Premium()
        _ = try await store.buyProduct(identifier: Self.monthly)
        await premium.refresh()
        #expect(premium.isActive)

        try store.expireSubscription(productIdentifier: Self.monthly)
        await premium.refresh()
        #expect(!premium.isActive)
    }

    @Test func premiumEndsAfterARefund() async throws {
        let premium = Premium()
        let transaction = try await store.buyProduct(identifier: Self.yearly)
        await premium.refresh()
        #expect(premium.isActive)

        try store.refundTransaction(identifier: UInt(transaction.id))
        try await wait {
            await premium.refresh()
            return !premium.isActive
        }
        #expect(!premium.isActive)
    }

    /// The test store needs a moment before a change shows up.
    private func wait(until isDone: @MainActor () async -> Bool) async throws {
        for _ in 1...50 {
            if await isDone() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
