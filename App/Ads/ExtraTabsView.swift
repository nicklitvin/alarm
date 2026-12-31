import SwiftUI

/// What the Extra Tabs purchase adds, and the button to buy it.
struct ExtraTabsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var purchases = Purchases.shared
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 6) {
                    Text("Extra Tabs")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Four more tabs beside your alarms. Pay once, keep them.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 18) {
                    feature("Timers", "Run several at once, plus a stopwatch", "timer")
                    feature("To-Do", "With reminders when they're due", "checklist")
                    feature("Notes", "Checklists, pictures and voice typing", "note.text")
                    feature("Calculator", "One tap away", "plus.forwardslash.minus")
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(spacing: 12) {
                    Text(purchases.price(of: .extraTabs).map { "\($0), one time" } ?? "One-time purchase")
                        .font(.headline)
                    Button(action: buy) {
                        Text("Get Extra Tabs")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)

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

    private func buy() {
        Analytics.tap(.tabsBuy)
        Task {
            message = await purchases.buy(.extraTabs)
            if purchases.hasExtraTabs { dismiss() }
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

/// One quiet line where the tab bar goes once you have the extra tabs: what they are. Tapping it says more.
struct ExtraTabsStrip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ForEach(["timer", "checklist", "note.text", "plus.forwardslash.minus"], id: \.self) { icon in
                    Image(systemName: icon).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text("Extra Tabs").foregroundStyle(.primary)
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
        .accessibilityLabel("Extra Tabs: timers, to-dos, notes and a calculator")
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
