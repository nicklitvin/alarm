import SwiftUI

/// Settings → Contact Support: a message to us, written and sent right here. It goes to Mixpanel, the
/// way the button counts do, but only when Send is tapped.
struct ContactSupportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSent = false
    @State private var height: CGFloat = 380
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            Group {
                if isSent {
                    MessageThanks()
                } else {
                    VStack(spacing: 16) {
                        MessageTitle(title: "Contact Support", subtitle: "Report a problem, or tell us what would make Skip Alarm better.")
                        MessageBox(placeholder: "Your message",
                                   note: "Sent without your name. Want a reply? Add your email address to the message.",
                                   text: $text, isWriting: $isWriting, onSend: send)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 20)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.systemGroupedBackground))
        .presentationSizing(.form.fitted(horizontal: false, vertical: true)) // iPad and the Mac
        .tint(.orange)
        .onAppear { isWriting = true }
    }

    private func send() {
        Analytics.sendFeedback(text, as: .supportSent)
        isWriting = false
        withAnimation(.snappy) { isSent = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            dismiss()
        }
    }
}

// MARK: - Shared with "Enjoying Skip Alarm?"

/// Where a message to us is written, with Send below it.
struct MessageBox: View {
    let placeholder: LocalizedStringKey
    let note: LocalizedStringKey
    @Binding var text: String
    var isWriting: FocusState<Bool>.Binding
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(4...8)
                .focused(isWriting)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(.separator)))
                .onChange(of: text) {
                    if text.count > FeedbackText.maxLength { text = String(text.prefix(FeedbackText.maxLength)) }
                }
            Text(note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onSend) {
                Text("Send").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(FeedbackText.clean(text).isEmpty)
        }
    }
}

struct MessageTitle: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// After Send.
struct MessageThanks: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            MessageTitle(title: "Thank You", subtitle: "Your message helps make Skip Alarm better.")
        }
    }
}
