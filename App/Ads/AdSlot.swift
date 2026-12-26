import SwiftUI
import UIKit
#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
import GoogleMobileAds
#endif

/// A tab's big orange button with a small ad above it (Alarms, Timers, To-Do and Notes).
///
/// The ad only takes up room once one has loaded, so offline the tab looks as if there were none.
/// Its X hides the ads for a while and offers Remove Ads. Bought: this is just the button.
/// Google's rules: the X and the orange button must be clear of the ad, so nobody taps it by accident.
struct AdSlot<Content: View>: View {
    @ViewBuilder let button: () -> Content

    @State private var noAds = NoAds.shared
    @State private var ads = AdSchedule.shared
    @State private var offering = false
    @State private var message: String?

    var body: some View {
        VStack(spacing: 16) {
            #if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
            if !noAds.isUnlocked, !ads.isHidden, !ScreenshotMode.isActive {
                AdBannerRow {
                    Analytics.tap(.adClose)
                    ads.hideForAWhile()
                    offering = true
                }
            }
            #endif
            button()
        }
        .animation(.snappy, value: noAds.isUnlocked)
        .animation(.snappy, value: ads.isHidden)
        .alert("Remove Ads?", isPresented: $offering) {
            Button(noAds.price.map { "Remove Ads for \($0)" } ?? "Remove Ads") {
                Analytics.tap(.noAdsBuyFromAd)
                Task { message = await noAds.buy() }
            }
            Button("Not Now", role: .cancel) { Analytics.tap(.noAdsNotNow) }
        } message: {
            Text("Upgrade to the no-ads version of Swiss Alarm. You pay once and ads are gone for good.")
        }
        .noAdsMessage($message)
    }
}

/// When ads were closed with the X: all four tabs stay clear of them for a while.
@MainActor
@Observable
final class AdSchedule {
    static let shared = AdSchedule()
    static let hiddenFor: Duration = .seconds(3600)

    private(set) var isHidden = false

    func hideForAWhile() {
        isHidden = true
        Task {
            // The continuous clock keeps going while the phone sleeps.
            try? await Task.sleep(for: Self.hiddenFor, clock: .continuous)
            isHidden = false
        }
    }
}

extension View {
    /// What came of buying or restoring.
    func noAdsMessage(_ message: Binding<String?>) -> some View {
        alert("Remove Ads", isPresented: Binding(get: { message.wrappedValue != nil },
                                                 set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) { Analytics.tap(.alertOK) }
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

/// Settings, on every tab: buy Remove Ads, or get an earlier purchase back.
struct RemoveAdsSection: View {
    @State private var noAds = NoAds.shared
    @State private var message: String?

    var body: some View {
        Section {
            if noAds.isUnlocked {
                Label("Ads Removed", systemImage: "checkmark.circle.fill")
            } else {
                Button {
                    Analytics.tap(.noAdsBuyFromSettings)
                    Task { message = await noAds.buy() }
                } label: {
                    HStack {
                        Label("Remove Ads", systemImage: "sparkles")
                        Spacer()
                        if let price = noAds.price { Text(price).foregroundStyle(.secondary) }
                    }
                }
                Button("Restore Purchase") {
                    Analytics.tap(.noAdsRestore)
                    Task { message = await noAds.restore() }
                }
            }
        } header: {
            Text("Ads")
        } footer: {
            Text(noAds.isUnlocked ? "Thank you for supporting Swiss Alarm." : "Pay once and ads are gone for good.")
        }
        .disabled(noAds.isWorking)
        .noAdsMessage($message)
    }
}

#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)

/// The banner (Google's standard 320 × 50) with its X beside it, never on top of it.
private struct AdBannerRow: View {
    let onClose: () -> Void
    @State private var loader = BannerLoader()

    var body: some View {
        Group {
            if loader.isLoaded {
                HStack(spacing: 8) {
                    BannerHost(banner: loader.banner)
                        .frame(width: 320, height: 50)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 50)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close Ad")
                }
                .transition(.opacity)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .animation(.snappy, value: loader.isLoaded)
        .onAppear { loader.loadIfNeeded() }
    }
}

private struct BannerHost: UIViewRepresentable {
    let banner: BannerView

    func makeUIView(context: Context) -> BannerView { banner }
    func updateUIView(_ view: BannerView, context: Context) {}
}

/// Loads one tab's banner. Google refreshes it by itself after that (set in AdMob).
@MainActor
@Observable
private final class BannerLoader: NSObject, BannerViewDelegate {
    private(set) var isLoaded = false
    /// Lazy: SwiftUI makes (and throws away) a loader each time the row is described.
    @ObservationIgnored lazy var banner = BannerView(adSize: AdSizeBanner)
    @ObservationIgnored private var lastTry = Date.distantPast

    private static var hasStarted = false
    /// Google's public test banner.
    private static let testUnit = "ca-app-pub-3940256099942544/2435281174"

    /// Debug builds and TestFlight installs show test ads (their App Store receipt is a sandbox
    /// one): tapping your own live ads can get an AdMob account suspended.
    private static var unit: String {
        #if DEBUG
        return testUnit
        #else
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" { return testUnit }
        return Bundle.main.object(forInfoDictionaryKey: "SwissAlarmBannerAdUnitID") as? String ?? ""
        #endif
    }

    func loadIfNeeded() {
        guard !isLoaded, !Self.unit.isEmpty, Date().timeIntervalSince(lastTry) > 60 else { return }
        lastTry = Date()
        if !Self.hasStarted {
            Self.hasStarted = true
            MobileAds.shared.start()
        }
        banner.adUnitID = Self.unit
        banner.delegate = self
        banner.rootViewController = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        banner.load(Request())
    }

    func bannerViewDidReceiveAd(_ bannerView: BannerView) { isLoaded = true }

    /// No connection or no ad to show: no room is taken up. A later visit to the tab tries again.
    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: any Error) {}

    func bannerViewDidRecordClick(_ bannerView: BannerView) { Analytics.tap(.adTap) }
}

#endif
