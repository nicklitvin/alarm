#if canImport(GoogleMobileAds) && !targetEnvironment(macCatalyst)
import Foundation
import Observation
import UIKit
import UserMessagingPlatform

/// Asks before any ads load where the law requires it (the EU, UK and Switzerland), with Google's own
/// form, written in AdMob under Privacy & messaging. Everywhere else no form comes up.
@MainActor
@Observable
final class AdConsent {
    static let shared = AdConsent()

    /// Ads may load: there was an answer (either one), or none is needed here.
    private(set) var canLoadAds = false
    /// Asking didn't work out (offline, say).
    private(set) var hasFailed = false
    /// Settings needs a row to change the answer.
    private(set) var hasChoices = false

    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private var lastTry = Date.distantPast

    /// Once per launch; again after a minute if it didn't work out. Waits until no sheet or alert is up.
    func askIfNeeded() {
        guard !canLoadAds, !isAsking, Date().timeIntervalSince(lastTry) > 60,
              UIApplication.shared.applicationState == .active,
              let root = Self.root, root.presentedViewController == nil else { return }
        isAsking = true
        lastTry = Date()
        Task {
            defer { isAsking = false }
            do {
                try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
                try await ConsentForm.loadAndPresentIfRequired(from: nil) // over whatever is open by now
            } catch {
                print("Skip Alarm: ad consent: \(error.localizedDescription)")
            }
            refresh()
            hasFailed = !canLoadAds
        }
    }

    /// The form again, from Settings.
    func change() async {
        try? await ConsentForm.presentPrivacyOptionsForm(from: nil)
        refresh()
    }

    private func refresh() {
        // With no connection this is still the last answer.
        canLoadAds = ConsentInformation.shared.canRequestAds
        hasChoices = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    private static var root: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    }
}
#endif
