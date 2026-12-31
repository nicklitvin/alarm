import Foundation
import Observation
import StoreKit
import WidgetKit

/// The two one-time purchases: Remove Ads, and Extra Tabs (Timers, To-Do, Notes and
/// Calculator). Neither includes the other. The App Store keeps them, so they come back by themselves on the same Apple
/// Account (or with Restore Purchase in settings).
@MainActor
@Observable
final class Purchases {
    static let shared = Purchases()

    /// The non-consumable in-app purchases in App Store Connect. Their prices are set there too.
    enum Item: String, CaseIterable {
        case removeAds = "com.nicklitvin.alarm.removeads"
        case extraTabs = "com.nicklitvin.alarm.extratabs"
    }

    private static let adsRemovedKey = "noAds.unlocked"

    // Remembered between launches, so someone who paid never sees an ad, or a missing tab, flash by.
    private(set) var adsRemoved: Bool
    private(set) var hasExtraTabs: Bool
    private(set) var isWorking = false
    private var products: [Item: Product] = [:]
    @ObservationIgnored private var updates: Task<Void, Never>?

    private init() {
        // The store pictures show every tab, unless one is taken of the free app.
        hasExtraTabs = ScreenshotMode.isActive ? !ScreenshotMode.showsFreeApp : AppSettings.hasExtraTabs
        adsRemoved = !ScreenshotMode.isActive && UserDefaults.standard.bool(forKey: Self.adsRemovedKey)
    }

    /// Nothing left to buy or restore (the Mac app has no ads).
    var ownsAll: Bool {
        #if targetEnvironment(macCatalyst)
        hasExtraTabs
        #else
        hasExtraTabs && adsRemoved
        #endif
    }

    /// "$1.99" in the buyer's own currency; nil until the App Store answers.
    func price(of item: Item) -> String? { products[item]?.displayPrice }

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
            await loadProducts()
        }
    }

    /// Buys it. Returns a message to show, or nil when there's nothing to say (bought or cancelled).
    func buy(_ item: Item) async -> String? {
        guard !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        await loadProducts()
        guard let product = products[item] else { return "The App Store isn't available right now. Please try again later." }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                set(adsRemoved: adsRemoved || item == .removeAds, hasExtraTabs: hasExtraTabs || item == .extraTabs)
                Analytics.tap(item == .extraTabs ? .tabsPurchased : .noAdsPurchased)
                return nil
            case .success(.unverified):
                return "The App Store couldn't confirm the purchase. Please try Restore Purchase in settings."
            case .pending:
                return "Your purchase is waiting for approval. It unlocks as soon as it's approved."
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
        switch (adsRemoved, hasExtraTabs) {
        case (true, true): return "Your purchases are back: no ads, and the extra tabs."
        case (true, false): return "Your purchase is back. Ads are gone."
        case (false, true): return "Your extra tabs are back."
        case (false, false): return "No earlier purchase was found for this Apple Account."
        }
    }

    func loadProducts() async {
        guard products.count < Item.allCases.count, !ScreenshotMode.isActive else { return }
        for product in (try? await Product.products(for: Item.allCases.map(\.rawValue))) ?? [] {
            if let item = Item(rawValue: product.id) { products[item] = product }
        }
    }

    /// What the App Store says is owned (it remembers this offline too).
    private func refresh() async {
        var owned = Set<Item>()
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil,
               let item = Item(rawValue: transaction.productID) { owned.insert(item) }
        }
        set(adsRemoved: owned.contains(.removeAds), hasExtraTabs: owned.contains(.extraTabs))
    }

    private func set(adsRemoved: Bool, hasExtraTabs: Bool) {
        if self.adsRemoved != adsRemoved { self.adsRemoved = adsRemoved }
        UserDefaults.standard.set(adsRemoved, forKey: Self.adsRemovedKey)
        AppSettings.store.set(hasExtraTabs, forKey: AppSettings.hasExtraTabsKey) // the widgets read it
        guard self.hasExtraTabs != hasExtraTabs else { return }
        self.hasExtraTabs = hasExtraTabs
        if !hasExtraTabs { AppNavigation.shared.tab = .alarms }
        // To-do and weekly reminders, and the widgets, only cover what can be opened.
        TodoController.shared.refreshReminders()
        WeeklyNudge.restart()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
