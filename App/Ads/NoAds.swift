import Foundation
import Observation
import StoreKit

/// "Remove Ads": a one-time purchase that takes the ads out of the app for good. The App Store
/// keeps the purchase, so it comes back by itself on the same Apple Account (or with Restore
/// Purchase in settings).
@MainActor
@Observable
final class NoAds {
    static let shared = NoAds()

    /// The non-consumable in-app purchase in App Store Connect. Its price is set there too.
    static let productID = "com.nicklitvin.alarm.removeads"
    private static let unlockedKey = "noAds.unlocked"

    /// Remembered between launches, so someone who paid never sees an ad flash by at launch.
    private(set) var isUnlocked = UserDefaults.standard.bool(forKey: NoAds.unlockedKey)
    private(set) var isWorking = false
    private var product: Product?
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// "$1.99" in the buyer's own currency; nil until the App Store answers.
    var price: String? { product?.displayPrice }

    /// Call once at launch.
    func start() {
        guard updates == nil else { return }
        // Purchases that finish later (Ask to Buy, another device) and refunds.
        updates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    /// Buys it. Returns a message to show, or nil when there's nothing to say (bought or cancelled).
    func buy() async -> String? {
        guard !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        await loadProduct()
        guard let product else { return "The App Store isn't available right now. Please try again later." }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                setUnlocked(true)
                Analytics.tap(.noAdsPurchased)
                return nil
            case .success(.unverified):
                return "The App Store couldn't confirm the purchase. Please try Restore Purchase in settings."
            case .pending:
                return "Your purchase is waiting for approval. Ads go away as soon as it's approved."
            case .userCancelled:
                return nil
            @unknown default:
                return nil
            }
        } catch {
            return "The purchase didn't go through. You weren't charged. Please try again."
        }
    }

    /// Restore Purchase: asks the App Store again. Always returns a message to show, unless cancelled.
    func restore() async -> String? {
        guard !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return nil
        } catch {
            return "The App Store isn't available right now. Please try again later."
        }
        await refresh()
        return isUnlocked ? "Your purchase is back. Ads are gone." : "No earlier purchase was found for this Apple Account."
    }

    private func loadProduct() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Self.productID]).first
    }

    /// What the App Store says is owned (it remembers this offline too).
    private func refresh() async {
        var owned = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Self.productID,
               transaction.revocationDate == nil { owned = true }
        }
        setUnlocked(owned)
    }

    private func setUnlocked(_ unlocked: Bool) {
        if isUnlocked != unlocked { isUnlocked = unlocked }
        UserDefaults.standard.set(unlocked, forKey: Self.unlockedKey)
    }
}
