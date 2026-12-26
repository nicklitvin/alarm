import SwiftUI
import UIKit

/// A text view that copies links as their addresses (the text keeps "[link](…)"; see LinkText).
/// The note editor and the to-do fields are both one of these.
class LinkTextView: UITextView {
    private var selectedRaw: String? {
        guard let text, selectedRange.length > 0, NSMaxRange(selectedRange) <= (text as NSString).length else { return nil }
        return (text as NSString).substring(with: selectedRange)
    }

    override func copy(_ sender: Any?) {
        guard let raw = selectedRaw, !LinkText.links(in: raw).isEmpty else { return super.copy(sender) }
        UIPasteboard.general.string = LinkText.expanded(raw)
    }

    override func cut(_ sender: Any?) {
        guard let raw = selectedRaw, !LinkText.links(in: raw).isEmpty else { return super.cut(sender) }
        super.cut(sender)
        UIPasteboard.general.string = LinkText.expanded(raw)
    }
}

/// What the note editor and the to-do fields share for links: how they look, tapping them, and
/// the Make Link / Remove Link menu.
@MainActor
enum LinkEditing {
    /// The hidden parts of a link ("[" and "](…)") are this small, so they take no room.
    private static let hiddenFont = UIFont.systemFont(ofSize: 0.1)

    /// Shows each link as the word "link" in blue, hiding the rest of it.
    static func style(_ storage: NSTextStorage, text: String) {
        let hidden: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.clear, .font: hiddenFont]
        for link in LinkText.links(in: text) {
            storage.addAttributes(hidden, range: NSRange(location: link.range.location, length: 1))
            let tail = NSMaxRange(link.labelRange)
            storage.addAttributes(hidden, range: NSRange(location: tail, length: NSMaxRange(link.range) - tail))
            storage.addAttribute(.foregroundColor, value: UIColor.systemBlue, range: link.labelRange)
            storage.removeAttribute(.strikethroughStyle, range: link.range)
        }
    }

    /// The link whose word "link" is at `point`, if any.
    static func link(at point: CGPoint, in textView: UITextView) -> LinkText.Link? {
        let text = textView.text ?? ""
        guard text.contains("[\(LinkText.label)](") else { return nil }
        for link in LinkText.links(in: text) {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: link.labelRange.location),
                  let end = textView.position(from: start, offset: link.labelRange.length),
                  let range = textView.textRange(from: start, to: end) else { continue }
            if textView.selectionRects(for: range).contains(where: { $0.rect.insetBy(dx: -4, dy: -6).contains(point) }) {
                return link
            }
        }
        return nil
    }

    static func open(_ link: LinkText.Link) {
        guard let url = LinkText.url(for: link.address) else { return }
        Analytics.tap(.linkOpen)
        UIApplication.shared.open(url)
    }

    /// The edit menu's extra items: Open, Copy and Remove Link on a link; Make Link on other
    /// selected text (for addresses that weren't spotted). `apply` puts the new text in place.
    static func menuItems(for range: NSRange, in textView: UITextView,
                          apply: @escaping (_ text: String, _ caret: Int) -> Void) -> [UIMenuElement] {
        let text = textView.text ?? ""
        // Only if nothing changed between showing the menu and picking from it.
        let unchanged = { [weak textView] in textView?.text == text }
        if let link = LinkText.link(at: range, in: text) {
            return [
                UIAction(title: "Open Link", image: UIImage(systemName: "safari")) { _ in open(link) },
                UIAction(title: "Copy Link", image: UIImage(systemName: "doc.on.doc")) { _ in
                    Analytics.tap(.linkCopy)
                    UIPasteboard.general.string = link.address
                },
                UIAction(title: "Remove Link", image: UIImage(systemName: "minus.circle")) { _ in
                    guard unchanged() else { return }
                    Analytics.tap(.linkRemove)
                    let result = LinkText.removeLink(link, in: text)
                    apply(result.text, result.caret)
                },
            ]
        }
        if let result = LinkText.makeLink(in: text, range: range) {
            return [UIAction(title: "Make Link", image: UIImage(systemName: "link")) { _ in
                guard unchanged() else { return }
                Analytics.tap(.linkMake)
                apply(result.text, result.caret)
            }]
        }
        return []
    }
}

/// A to-do's title or details: grows with its text like a vertical TextField, and shows links as
/// a blue "link" (tap to open; select text and pick Make Link to link it by hand).
struct LinkTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    var font: UIFont = .preferredFont(forTextStyle: .body)
    var textColor: UIColor = .label
    var strikethrough = false
    /// Return finishes typing (no line breaks), or types a new line.
    var allowsNewlines = false
    var onReturn: () -> Void = {}

    func makeUIView(context: Context) -> UITextView {
        let view = LinkTextView()
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.returnKeyType = allowsNewlines ? .default : .done
        view.adjustsFontForContentSizeCategory = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.delegate = context.coordinator
        view.accessibilityLabel = placeholder

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        context.coordinator.textView = view
        view.text = text
        context.coordinator.restyle()
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        let styleChanged = coordinator.parent.textColor != textColor || coordinator.parent.strikethrough != strikethrough
            || coordinator.parent.font != font
        coordinator.parent = self
        if view.text != text {
            view.text = text
            coordinator.restyle()
        } else if styleChanged {
            coordinator.restyle()
        }
        if isFocused, !view.isFirstResponder {
            DispatchQueue.main.async { view.becomeFirstResponder() }
        } else if !isFocused, view.isFirstResponder {
            DispatchQueue.main.async { view.resignFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else {
            let natural = uiView.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
            return CGSize(width: ceil(natural.width), height: ceil(natural.height))
        }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height))
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: LinkTextField
        weak var textView: UITextView?
        private var lastCaret: Int?
        private var isReplacing = false
        /// Where a space or Return was just typed: an address right before it becomes a link.
        private var linkCheckAt: Int?

        init(parent: LinkTextField) { self.parent = parent }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            // An address typed last (no space after it) becomes a link when you're done.
            let caret = textView.selectedRange.location
            if let result = LinkText.linkifyAddress(endingAt: caret, in: textView.text ?? "") {
                replace(with: result.text, caret: caret + result.growth)
            }
            if parent.isFocused { parent.isFocused = false }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let selection = textView.selectedRange
            defer { lastCaret = textView.selectedRange.location }
            guard !isReplacing, selection.length == 0, textView.markedTextRange == nil else { return }
            if let caret = LinkText.caret(selection.location, previous: lastCaret, in: textView.text ?? "") {
                textView.selectedRange = NSRange(location: caret, length: 0)
            }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            let text = textView.text ?? ""
            if !parent.allowsNewlines, replacement == "\n" {
                parent.onReturn()
                return false
            }
            guard textView.markedTextRange == nil else { return true }
            // No line breaks in a one-line field: a pasted one becomes a space.
            let cleaned = parent.allowsNewlines ? replacement
                : replacement.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
            if let result = LinkText.edit(in: text, range: range, replacement: cleaned) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            if cleaned != replacement {
                let newText = (text as NSString).replacingCharacters(in: range, with: cleaned)
                replace(with: newText, caret: range.location + (cleaned as NSString).length)
                return false
            }
            if range.length == 0, [" ", "\n", "\t"].contains(replacement) { linkCheckAt = range.location }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            guard textView.markedTextRange == nil else { return }
            if let at = linkCheckAt {
                linkCheckAt = nil
                if let result = LinkText.linkifyAddress(endingAt: at, in: textView.text ?? "") {
                    replace(with: result.text, caret: textView.selectedRange.location + result.growth)
                    return
                }
            }
            restyle()
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            let extra = LinkEditing.menuItems(for: range, in: textView) { [weak self] text, caret in
                self?.replace(with: text, caret: caret)
            }
            return extra.isEmpty ? nil : UIMenu(children: extra + suggestedActions)
        }

        // MARK: Tapping a link

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let textView else { return false }
            return LinkEditing.link(at: touch.location(in: textView), in: textView) != nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view === textView
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            guard let textView, let link = LinkEditing.link(at: recognizer.location(in: textView), in: textView) else { return }
            LinkEditing.open(link)
        }

        // MARK: Text

        func replace(with newText: String, caret: Int) {
            guard let textView else { return }
            isReplacing = true
            textView.text = newText
            textView.selectedRange = NSRange(location: min(caret, (newText as NSString).length), length: 0)
            isReplacing = false
            lastCaret = textView.selectedRange.location
            parent.text = newText
            restyle()
        }

        func restyle() {
            guard let textView else { return }
            let storage = textView.textStorage
            let text = textView.text ?? ""
            var base: [NSAttributedString.Key: Any] = [.font: parent.font, .foregroundColor: parent.textColor]
            if parent.strikethrough { base[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            storage.beginEditing()
            storage.setAttributes(base, range: NSRange(location: 0, length: storage.length))
            LinkEditing.style(storage, text: text)
            storage.endEditing()
            textView.typingAttributes = base
        }
    }
}

extension View {
    /// Gray placeholder text over an empty LinkTextField (it has none of its own).
    func linkPlaceholder(_ text: String, font: Font, showing: Bool) -> some View {
        overlay(alignment: .topLeading) {
            if showing {
                Text(text)
                    .font(font)
                    .foregroundStyle(.tertiary)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
