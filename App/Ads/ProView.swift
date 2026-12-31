import SwiftUI

/// What Pro adds, with Remove Ads as the smaller choice below it.
struct ProView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var purchases = Purchases.shared
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 6) {
                    Text("Skip Alarm Pro")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Four more tabs and no ads. Pay once, keep it.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 18) {
                    feature("Timers", "Run several at once, plus a stopwatch", "timer")
                    feature("To-Do", "With reminders when they're due", "checklist")
                    feature("Notes", "Checklists, pictures and voice typing", "note.text")
                    feature("Calculator", "One tap away", "plus.forwardslash.minus")
                    #if !targetEnvironment(macCatalyst)
                    feature("No Ads", "On any tab", "nosign")
                    #endif
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(spacing: 12) {
                    Text(purchases.price(of: .pro).map { "\($0), one time" } ?? "One-time purchase")
                        .font(.headline)
                    Button { buy(.pro, .proBuy) } label: {
                        Text("Get Pro")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)

                    #if !targetEnvironment(macCatalyst)
                    if !purchases.adsRemoved {
                        Button { buy(.removeAds, .noAdsBuyFromPro) } label: {
                            VStack(spacing: 2) {
                                Text("Just Remove Ads").font(.headline)
                                Text(purchases.price(of: .removeAds).map { "\($0), one time" } ?? "One-time purchase")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                    }
                    #endif

                    Button("Restore Purchase") {
                        Analytics.tap(.noAdsRestore)
                        Task {
                            message = await purchases.restore()
                        }
                    }
                    .font(.subheadline)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 36)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.systemGroupedBackground))
        .presentationDragIndicator(.visible)
        .disabled(purchases.isWorking)
        .tint(.orange)
        .purchaseMessage($message)
        .task { await purchases.loadProducts() }
    }

    private func buy(_ item: Purchases.Item, _ event: AnalyticsEvent) {
        Analytics.tap(event)
        Task {
            message = await purchases.buy(item)
            // Bought: the ads are gone, and with Pro the tabs are there.
            if item == .pro ? purchases.hasPro : purchases.adsRemoved { dismiss() }
        }
    }

    private func feature(_ title: String, _ detail: String, _ systemImage: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One quiet line where the tab bar is with Pro: the four tabs it adds. Tapping it says more.
struct ProStrip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ForEach(["timer", "checklist", "note.text", "plus.forwardslash.minus"], id: \.self) { icon in
                    Image(systemName: icon).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text("More with Pro").foregroundStyle(.primary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 15, weight: .medium))
            .padding(.horizontal, 18)
            .frame(maxWidth: 400)
            .frame(height: 44)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
        .accessibilityLabel("More with Pro: timers, to-dos, notes and a calculator")
    }
}

extension View {
    /// What came of buying or restoring.
    func purchaseMessage(_ message: Binding<String?>) -> some View {
        alert("Purchases", isPresented: Binding(get: { message.wrappedValue != nil },
                                                set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) { Analytics.tap(.alertOK) }
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
