import SwiftUI
import UIKit
#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
import GoogleMobileAds
#endif

/// A tab's big orange button with a small ad above it (Alarms, Timers, To-Do and Notes).
///
/// The ad only takes up room once one has loaded, so offline the tab looks as if there were none.
/// The small Remove Ads button above it opens Apple's payment sheet. Bought: this is just the button.
/// Google's rules: both buttons must be clear of the ad, so nobody taps it by accident.
struct AdSlot<Content: View>: View {
    @ViewBuilder let button: () -> Content

    @State private var noAds = NoAds.shared
    @State private var message: String?

    var body: some View {
        VStack(spacing: 16) {
            #if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
            if !noAds.isUnlocked, !ScreenshotMode.isActive {
                AdBannerRow {
                    Analytics.tap(.noAdsBuyFromAd)
                    Task { message = await noAds.buy() }
                }
                .disabled(noAds.isWorking)
            }
            #endif
            button()
        }
        .animation(.snappy, value: noAds.isUnlocked)
        .noAdsMessage($message)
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
                        Text("Remove Ads")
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

/// The banner, as wide as the screen, with a small Remove Ads capsule above its right end, never on it.
private struct AdBannerRow: View {
    let onRemove: () -> Void
    @State private var loader = BannerLoader()

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            // Always there, so the width is known before the first ad is asked for.
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { loader.show(width: $0) }
            if loader.isLoaded {
                Button(action: onRemove) {
                    HStack(spacing: 5) {
                        Text("Remove Ads")
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(.regularMaterial, in: .capsule)
                    .overlay(Capsule().strokeBorder(Color(.separator), lineWidth: 0.5))
                    // Easier to hit, on the sides away from the ad.
                    .padding([.top, .leading], 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .accessibilityLabel("Remove Ads")
                BannerHost(banner: loader.banner)
                    .frame(width: loader.size.width, height: loader.size.height)
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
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
    /// Google picks the height that suits the width: about 50 to 65 points on an iPhone.
    private(set) var size = CGSize.zero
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

    /// The room across the screen; a turned iPhone or resized iPad window gets a new ad that fits.
    func show(width: CGFloat) {
        guard width > 0, width != size.width else { return }
        let fitting = currentOrientationAnchoredAdaptiveBanner(width: width)
        banner.adSize = fitting
        size = CGSize(width: width, height: fitting.size.height)
        isLoaded = false
        lastTry = .distantPast
        loadIfNeeded()
    }

    func loadIfNeeded() {
        guard !isLoaded, size.width > 0, !Self.unit.isEmpty, Date().timeIntervalSince(lastTry) > 60 else { return }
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
