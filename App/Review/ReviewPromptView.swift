import StoreKit
import SwiftUI

extension View {
    /// Goes on the app's root: asks how you like the app when `ReviewPrompt` finds a good time.
    func reviewPrompt() -> some View { modifier(ReviewPromptModifier()) }
}

private struct ReviewPromptModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var prompt = ReviewPrompt.shared
    @State private var navigation = AppNavigation.shared
    @State private var answer: ReviewPromptView.Answer?

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                if scenePhase == .active { await prompt.watch() }
                if scenePhase == .background { prompt.appWentToBackground() }
            }
            // A widget or notification was tapped: out of the way.
            .onChange(of: navigation.linkOpenCount) { prompt.isShowing = false }
            .sheet(isPresented: $prompt.isShowing, onDismiss: closed) {
                ReviewPromptView(answer: $answer)
            }
    }

    private func closed() {
        defer { answer = nil }
        guard answer == .yes else {
            if answer == nil { Analytics.tap(.reviewClose) }
            return
        }
        Task {
            // Apple's own star rating, once the sheet is out of the way. (It never shows in TestFlight.)
            try? await Task.sleep(for: .seconds(0.6))
            requestReview()
        }
    }
}

/// "Enjoying Skip Alarm?" Yes leads to Apple's rating pop-up, no to a box for what's wrong.
struct ReviewPromptView: View {
    enum Answer { case yes, no }

    @Binding var answer: Answer?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var text = ""
    @State private var isSent = false
    @State private var height: CGFloat = 220
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            Group {
                if isSent { thanks } else if answer == .no { feedback } else { question }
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
        .presentationBackground(Color(.systemGroupedBackground)) // glass lets the orange button show through
        .presentationSizing(.form.fitted(horizontal: false, vertical: true)) // iPad and the Mac
        .tint(.orange)
    }

    private var question: some View {
        VStack(spacing: 24) {
            title("Enjoying Skip Alarm?", "Tell us either way. It takes a second.")
            HStack(spacing: 12) {
                Button {
                    Analytics.tap(.reviewNo)
                    withAnimation(.snappy) { answer = .no }
                    isWriting = true
                } label: { label("Not Really") }
                    .buttonStyle(.bordered)
                Button {
                    ReviewPrompt.shared.likesIt()
                    answer = .yes
                    dismiss()
                } label: { label("Yes, I Like It") }
                    .buttonStyle(.borderedProminent)
            }
            .buttonBorderShape(.capsule)
        }
    }

    private var feedback: some View {
        VStack(spacing: 16) {
            title("What Could Be Better?", "Tell us what you didn't like.")
            TextField("What didn't you like?", text: $text, axis: .vertical)
                .lineLimit(4...8)
                .focused($isWriting)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(.separator)))
                .onChange(of: text) {
                    if text.count > FeedbackText.maxLength { text = String(text.prefix(FeedbackText.maxLength)) }
                }
            Text("Sent without your name. Please leave out anything private.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Analytics.sendFeedback(text)
                isWriting = false
                withAnimation(.snappy) { isSent = true }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    dismiss()
                }
            } label: { label("Send") }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(FeedbackText.clean(text).isEmpty)
            // Apple doesn't allow steering unhappy people away from the App Store: it's here too.
            Button("Write an App Store Review") {
                Analytics.tap(.reviewAppStoreLink)
                openURL(ReviewPrompt.appStorePage)
                dismiss()
            }
            .font(.subheadline)
        }
    }

    private var thanks: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            title("Thank You", "Your message helps make Skip Alarm better.")
        }
    }

    private func title(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
    }
}
