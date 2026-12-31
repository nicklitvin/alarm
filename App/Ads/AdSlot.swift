import SwiftUI
import UIKit
#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
import GoogleMobileAds
#endif

/// A tab's big orange button with an ad card above it (Alarms, Timers, To-Do and Notes). Without
/// the extra tabs, a line below it says what they are.
///
/// The card is there from the start, at its final size: the ad fades into it, so nothing on the tab
/// moves while one loads. The Remove Ads button on it buys that right away.
struct AdSlot<Content: View>: View {
    let tab: AppTab
    @ViewBuilder let button: () -> Content

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var purchases = Purchases.shared
    @State private var message: String?

    var body: some View {
        VStack(spacing: 12) {
            #if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
            if !purchases.adsRemoved, !ScreenshotMode.isActive {
                AdCard(loader: .for(tab), isBusy: purchases.isWorking) {
                    Analytics.tap(.noAdsBuyFromAd)
                    Task { message = await purchases.buy(.removeAds) }
                }
            }
            #endif
            button()
            // Not sideways on an iPhone, where the list needs the room.
            if !purchases.hasExtraTabs, verticalSizeClass != .compact {
                ExtraTabsStrip {
                    Analytics.tap(.tabsStrip)
                    AppNavigation.shared.showsExtraTabs = true
                }
            }
        }
        .animation(.snappy, value: purchases.adsRemoved)
        .purchaseMessage($message)
    }
}

/// Settings, on every tab: Extra Tabs, Remove Ads (the Mac app has no ads), or get an earlier purchase back.
struct PurchasesSection: View {
    @State private var purchases = Purchases.shared
    @State private var message: String?
    @State private var showsExtraTabs = false
    #if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
    @State private var consent = AdConsent.shared
    #endif

    var body: some View {
        Section("Purchases") {
            if purchases.hasExtraTabs {
                SettingsLabel("Extra Tabs Added", "Thank you for supporting Skip Alarm", systemImage: "checkmark.circle")
            } else {
                Button {
                    Analytics.tap(.tabsFromSettings)
                    showsExtraTabs = true
                } label: {
                    SettingsLabel("Extra Tabs", "Timers, to-dos, notes and a calculator", systemImage: "square.grid.2x2")
                }
                .sheet(isPresented: $showsExtraTabs) { ExtraTabsView() }
            }
            #if !targetEnvironment(macCatalyst)
            if purchases.adsRemoved {
                SettingsLabel("Ads Removed", "Thank you for supporting Skip Alarm", systemImage: "checkmark.circle")
            } else {
                Button {
                    Analytics.tap(.noAdsBuyFromSettings)
                    Task { message = await purchases.buy(.removeAds) }
                } label: {
                    SettingsLabel("Remove Ads", purchases.price(of: .removeAds).map { "\($0), one time" } ?? "One-time purchase", systemImage: "nosign")
                }
            }
            #endif
            if !purchases.ownsAll {
                Button {
                    Analytics.tap(.noAdsRestore)
                    Task { message = await purchases.restore() }
                } label: {
                    SettingsLabel("Restore Purchase", "If you've already paid", systemImage: "arrow.clockwise")
                }
            }
            #if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
            if !purchases.adsRemoved, consent.hasChoices {
                Button {
                    Analytics.tap(.adPrivacyChoices)
                    Task { await consent.change() }
                } label: {
                    SettingsLabel("Ad Privacy Choices", "Change what you agreed to", systemImage: "slider.horizontal.3")
                }
            }
            #endif
        }
        .disabled(purchases.isWorking)
        .purchaseMessage($message)
    }
}

#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)

/// The ad as a card that sits with the tab's own: same margins, color and rounded corners. The orange
/// "Ad" tag stays on it at all times (Google requires ads to be marked).
private struct AdCard: View {
    let loader: AdCardLoader
    let isBusy: Bool
    let onRemove: () -> Void
    @State private var consent = AdConsent.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Ad")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(.orange, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Spacer(minLength: 0)
                Button(action: onRemove) {
                    HStack(spacing: 4) {
                        Text("Remove Ads")
                        Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Color(.tertiarySystemFill), in: .capsule)
                    // Easier to hit, on the sides away from the ad.
                    .padding([.top, .leading], 10)
                    .contentShape(Rectangle())
                    .padding([.top, .leading], -10)
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel("Remove Ads")
            }
            ZStack {
                if let ad = loader.ad {
                    NativeAdRow(ad: ad).transition(.opacity)
                } else if loader.hasFailed || consent.hasFailed {
                    // Offline, or no ad to show: the card keeps its place.
                    Text("Ads help keep Skip Alarm free.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                } else {
                    AdPlaceholder().transition(.opacity)
                }
            }
            .frame(height: NativeAdRow.height)
            .animation(.easeOut(duration: 0.2), value: loader.ad == nil)
            .animation(.easeOut(duration: 0.2), value: loader.hasFailed)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 3) // the list scrolls underneath
        .scenePadding(.horizontal) // the lists' own margins
        .task(id: consent.canLoadAds) {
            // While the tab is showing: consent where it's needed, the first ad, then a new one now and then.
            while !Task.isCancelled {
                if consent.canLoadAds { loader.loadIfNeeded() } else { consent.askIfNeeded() }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
}

/// Gray shapes where the ad's icon, text and button will be.
private struct AdPlaceholder: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().frame(width: 130, height: 10)
                Capsule().frame(width: 90, height: 8)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color(.tertiarySystemFill))
        .accessibilityHidden(true)
    }
}

/// The ad itself: icon, headline, a line of text and its button. Taps go through Google's view, which
/// also puts its AdChoices mark in the top right corner, so the button keeps below that.
private struct NativeAdRow: UIViewRepresentable {
    static let height: CGFloat = 52
    let ad: NativeAd

    func makeUIView(context: Context) -> NativeAdView {
        let view = NativeAdView()

        let icon = UIImageView()
        icon.contentMode = .scaleAspectFill
        icon.clipsToBounds = true
        icon.layer.cornerRadius = 10
        icon.layer.cornerCurve = .continuous

        let headline = UILabel()
        headline.font = .systemFont(ofSize: 15, weight: .semibold)
        headline.textColor = .label

        let body = UILabel()
        body.font = .systemFont(ofSize: 13)
        body.textColor = .secondaryLabel

        let button = UIButton(type: .custom)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        button.setTitleColor(.systemOrange, for: .normal)
        button.backgroundColor = .systemOrange.withAlphaComponent(0.15)
        button.layer.cornerRadius = 14
        button.isUserInteractionEnabled = false // so Google's view gets the tap
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)

        let text = UIStackView(arrangedSubviews: [headline, body])
        text.axis = .vertical
        text.spacing = 2
        let row = UIStackView(arrangedSubviews: [icon, text])
        row.spacing = 12
        row.alignment = .center

        for v in [row, button] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let buttonWidth = button.widthAnchor.constraint(equalToConstant: 0)
        context.coordinator.buttonWidth = buttonWidth
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 48),
            icon.heightAnchor.constraint(equalToConstant: 48),
            row.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            row.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            row.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -10),
            button.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            button.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            button.heightAnchor.constraint(equalToConstant: 28),
            buttonWidth,
        ])
        view.iconView = icon
        view.headlineView = headline
        view.bodyView = body
        view.callToActionView = button
        return view
    }

    func updateUIView(_ view: NativeAdView, context: Context) {
        guard view.nativeAd !== ad else { return }
        (view.iconView as? UIImageView)?.image = ad.icon?.image
        view.iconView?.isHidden = ad.icon?.image == nil // the text moves over
        (view.headlineView as? UILabel)?.text = ad.headline
        (view.bodyView as? UILabel)?.text = ad.body
        view.bodyView?.isHidden = ad.body == nil
        if let button = view.callToActionView as? UIButton {
            button.setTitle(ad.callToAction, for: .normal)
            button.isHidden = ad.callToAction == nil
            let title = button.titleLabel?.intrinsicContentSize.width ?? 0
            context.coordinator.buttonWidth?.constant = ad.callToAction == nil ? 0 : min(title + 24, 130)
        }
        // Last, so everything above is in place when Google's view takes over.
        view.nativeAd = ad
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var buttonWidth: NSLayoutConstraint?
    }
}

/// Loads one tab's ad. Kept for as long as the app runs, so the ad is still there when you come back.
@MainActor
@Observable
private final class AdCardLoader: NSObject, NativeAdLoaderDelegate, NativeAdDelegate {
    private(set) var ad: NativeAd?
    /// The first ad didn't come (offline, say).
    private(set) var hasFailed = false
    @ObservationIgnored private var loader: AdLoader?
    @ObservationIgnored private var lastTry = Date.distantPast

    private static var all: [AppTab: AdCardLoader] = [:]
    private static var hasStarted = false
    /// Google's public test unit for native ads.
    private static let testUnit = "ca-app-pub-3940256099942544/3986624511"

    static func `for`(_ tab: AppTab) -> AdCardLoader {
        if let loader = all[tab] { return loader }
        let loader = AdCardLoader()
        all[tab] = loader
        return loader
    }

    /// Debug builds and TestFlight installs show test ads (their App Store receipt is a sandbox
    /// one): tapping your own live ads can get an AdMob account suspended.
    private static var unit: String {
        #if DEBUG
        return testUnit
        #else
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" { return testUnit }
        return Bundle.main.object(forInfoDictionaryKey: "SwissAlarmNativeAdUnitID") as? String ?? ""
        #endif
    }

    /// At most once a minute until there's an ad, then every two. The old ad stays up meanwhile.
    func loadIfNeeded() {
        guard UIApplication.shared.applicationState == .active, loader?.isLoading != true, !Self.unit.isEmpty,
              Date().timeIntervalSince(lastTry) > (ad == nil ? 60 : 120) else { return }
        lastTry = Date()
        if !Self.hasStarted {
            Self.hasStarted = true
            MobileAds.shared.start()
        }
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        let next = AdLoader(adUnitID: Self.unit, rootViewController: root, adTypes: [.native], options: nil)
        next.delegate = self
        loader = next
        next.load(Request())
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        nativeAd.delegate = self
        ad = nativeAd
        hasFailed = false
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: any Error) {
        if ad == nil { hasFailed = true }
    }

    func nativeAdDidRecordClick(_ nativeAd: NativeAd) { Analytics.tap(.adTap) }
}

#endif
