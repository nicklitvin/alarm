import SwiftUI
import UIKit

/// Lets the checklist button reach the text view (it needs the cursor position).
@MainActor
final class NoteEditorCommands {
    fileprivate weak var coordinator: NoteBodyEditor.Coordinator?

    /// Turns the current line(s) into a numbered, bulleted or checklist list, or back into text.
    func toggleList(_ style: NoteChecklist.ListStyle) { coordinator?.toggleList(style) }

    /// Starts typing at the beginning of the first line (Return in the title).
    func editFirstLine() { coordinator?.editFirstLine() }

    /// Puts the current line(s) in a copyable section, or takes the section away.
    func toggleSection() { coordinator?.toggleSection() }

    /// Dictation: a new stretch of spoken text starts (at the cursor while typing, otherwise on a
    /// new line at the end; after a pause, right after the last stretch).
    func beginDictation() { coordinator?.beginDictation() }
    /// What's been said in this stretch so far, in place of the last update. False if the note was
    /// changed some other way meanwhile (dictation should stop).
    func dictate(_ spoken: String) -> Bool { coordinator?.dictate(spoken) ?? false }
    func endDictation() { coordinator?.endDictation() }
}

/// The note's body: a text view that draws checklist items (☐ / ☑ lines) as tappable boxes,
/// strikes through done items, and continues checklists and bulleted lists (•) on Return.
/// A text view that draws round checkboxes (like the To-Do tab's) over checklist items. The box
/// characters stay in the text, invisible, so the note's text and copying are unchanged.
final class ChecklistTextView: LinkTextView {
    private var circles: [UIImageView] = []
    /// Pictures, drawn over their hidden "[image:…]" lines.
    private var pictures: [UIImageView] = []
    private var lastWidth: CGFloat = 0

    /// Pasting a picture (the coordinator saves it and puts it in the text).
    var onPasteImage: ((UIImage) -> Void)?
    /// The width changed (rotation, Split View): pictures need new heights.
    var onWidthChange: (() -> Void)?
    /// Delete on a picture's menu (the picture's position among the note's pictures).
    var onDeletePicture: ((Int) -> Void)?
    /// A copyable section's copy button, or swiping it away (the section's position in the note).
    var onCopySection: ((Int) -> Void)?
    var onDeleteSection: ((Int) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width != lastWidth {
            lastWidth = bounds.width
            onWidthChange?()
        }
        updateCircles()
        updatePictures()
        updateSections()
    }

    // MARK: Copyable sections

    /// A section's text sits this far in from its border…
    static let sectionTextInset: CGFloat = 12
    /// …and leaves this much room on the right for the copy button.
    static let sectionButtonRoom: CGFloat = 40
    /// The hidden "```" lines are this tall: the padding above and below the text.
    static let sectionFenceHeight: CGFloat = 10

    private var sectionBoxes: [UIView] = []
    private var copyButtons: [UIButton] = []
    /// Each section's box (in this view's coordinates; .null if it isn't laid out).
    fileprivate private(set) var sectionFrames: [CGRect] = []
    /// The section whose copy button was just pressed: it shows a checkmark for a moment.
    private var copied: (index: Int, until: Date)?
    private var swipe: (index: Int, frame: CGRect, cover: UIView, card: UIView)?
    private var swipeDelegate: SectionSwipeDelegate?

    /// Swiping a section left deletes it (a finger, or two fingers on a trackpad on the Mac).
    func installSectionSwipe() {
        let delegate = SectionSwipeDelegate(view: self)
        swipeDelegate = delegate
        let pan = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
        pan.allowedScrollTypesMask = .continuous
        pan.delegate = delegate
        addGestureRecognizer(pan)
        // Scrolling waits for a moment to see if this is a sideways swipe on a section.
        panGestureRecognizer.require(toFail: pan)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: ChecklistTextView, _) in view.setNeedsLayout() }
    }

    /// A rounded gray box behind each section, with a copy button in its top-right corner. It's
    /// outlined in orange while the whole section is selected (Delete then removes it).
    func updateSections() {
        let sections = NoteSections.sections(in: text ?? "")
        while sectionBoxes.count < sections.count {
            let box = UIView()
            box.isUserInteractionEnabled = false
            box.layer.cornerRadius = 12
            box.layer.cornerCurve = .continuous
            insertSubview(box, at: 0) // behind the text
            sectionBoxes.append(box)

            let button = UIButton(type: .system)
            button.tag = copyButtons.count
            button.tintColor = .systemOrange
            button.accessibilityLabel = "Copy"
            button.addAction(UIAction { [weak self, weak button] _ in
                guard let self, let button else { return }
                Analytics.tap(.editorCopySection)
                self.copySection(button.tag)
            }, for: .primaryActionTriggered)
            addSubview(button)
            copyButtons.append(button)
        }
        let selection = selectedRange
        let symbol = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium)
        var frames: [CGRect] = []
        for (index, box) in sectionBoxes.enumerated() {
            let button = copyButtons[index]
            guard index < sections.count,
                  let top = lineFrame(atOffset: sections[index].open.location),
                  let bottom = lineFrame(atOffset: sections[index].close.location) else {
                box.isHidden = true
                button.isHidden = true
                if index < sections.count { frames.append(.null) }
                continue
            }
            let frame = CGRect(x: textContainerInset.left, y: top.minY, width: pictureWidth, height: max(bottom.maxY - top.minY, 44))
            frames.append(frame)
            let selected = selection == sections[index].whole
            box.frame = frame
            // A light gray fill (the grouped background color), outlined in orange while selected.
            box.layer.borderWidth = selected ? 2 : 0
            box.layer.borderColor = UIColor.systemOrange.resolvedColor(with: traitCollection).cgColor
            box.backgroundColor = .secondarySystemBackground
            box.isHidden = false
            let justCopied = copied.map { $0.index == index && $0.until > Date() } ?? false
            button.setImage(UIImage(systemName: justCopied ? "checkmark" : "doc.on.doc", withConfiguration: symbol), for: .normal)
            button.accessibilityLabel = justCopied ? "Copied" : "Copy"
            button.frame = CGRect(x: frame.maxX - 38, y: frame.minY + 4, width: 34, height: 34)
            button.isHidden = false
        }
        sectionFrames = frames
    }

    private func copySection(_ index: Int) {
        onCopySection?(index)
        copied = (index, Date().addingTimeInterval(1.5))
        setNeedsLayout()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.setNeedsLayout() }
    }

    /// The section whose box is at `point`, if any.
    fileprivate func sectionIndex(at point: CGPoint) -> Int? {
        sectionFrames.firstIndex { !$0.isNull && $0.contains(point) }
    }

    /// The section whose border area (above, below or left of its text, not the text itself) is at
    /// `point`: tapping there selects the whole section.
    func sectionEdge(at point: CGPoint) -> Int? {
        guard let index = sectionIndex(at: point) else { return nil }
        let frame = sectionFrames[index]
        if copyButtons.indices.contains(index), copyButtons[index].frame.contains(point) { return nil }
        let inText = point.y > frame.minY + Self.sectionFenceHeight && point.y < frame.maxY - Self.sectionFenceHeight
            && point.x > frame.minX + Self.sectionTextInset
        return inText ? nil : index
    }

    @objc private func swiped(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            let start = pan.location(in: self).applying(CGAffineTransform(translationX: -pan.translation(in: self).x,
                                                                          y: -pan.translation(in: self).y))
            guard let index = sectionIndex(at: start) ?? sectionIndex(at: pan.location(in: self)) else { return }
            let frame = sectionFrames[index]
            // The section slides left as a picture of itself, uncovering red with a trash can.
            let cover = UIView(frame: frame)
            cover.backgroundColor = .systemBackground
            let red = UIView(frame: cover.bounds)
            red.backgroundColor = .systemRed
            red.layer.cornerRadius = 12
            red.layer.cornerCurve = .continuous
            let trash = UIImageView(image: UIImage(systemName: "trash.fill"))
            trash.tintColor = .white
            trash.sizeToFit()
            trash.center = CGPoint(x: red.bounds.maxX - 32, y: red.bounds.midY)
            red.addSubview(trash)
            cover.addSubview(red)
            guard let card = resizableSnapshotView(from: frame, afterScreenUpdates: false, withCapInsets: .zero) else { return }
            card.frame = frame
            card.backgroundColor = .systemBackground
            addSubview(cover)
            addSubview(card)
            swipe = (index, frame, cover, card)
        case .changed:
            guard let swipe else { return }
            swipe.card.frame.origin.x = swipe.frame.minX + min(0, pan.translation(in: self).x)
        case .ended, .cancelled, .failed:
            guard let swipe else { return }
            self.swipe = nil
            let distance = -min(0, pan.translation(in: self).x)
            let delete = pan.state == .ended && (distance > swipe.frame.width * 0.4 || pan.velocity(in: self).x < -900)
            if delete {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                UIView.animate(withDuration: 0.18, animations: {
                    swipe.card.frame.origin.x = swipe.frame.minX - swipe.frame.width - 40
                }, completion: { _ in
                    swipe.card.removeFromSuperview()
                    self.onDeleteSection?(swipe.index)
                    UIView.animate(withDuration: 0.15, animations: { swipe.cover.alpha = 0 }) { _ in swipe.cover.removeFromSuperview() }
                })
            } else {
                UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, animations: {
                    swipe.card.frame.origin.x = swipe.frame.minX
                }, completion: { _ in
                    swipe.card.removeFromSuperview()
                    swipe.cover.removeFromSuperview()
                })
            }
        default:
            break
        }
    }

    /// The frame (in this view's coordinates) of the line that starts at `offset`.
    private func lineFrame(atOffset offset: Int) -> CGRect? {
        guard let layout = textLayoutManager,
              let content = layout.textContentManager,
              let location = content.location(content.documentRange.location, offsetBy: offset) else { return nil }
        layout.ensureLayout(for: NSTextRange(location: location))
        guard let fragment = layout.textLayoutFragment(for: location) else { return nil }
        return fragment.layoutFragmentFrame.offsetBy(dx: 0, dy: textContainerInset.top)
    }

    /// The round checkbox's size for the note's text size.
    static func circleSize(for font: UIFont) -> CGFloat { font.pointSize * 1.25 }

    // MARK: Pasting pictures

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), UIPasteboard.general.hasImages { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        if UIPasteboard.general.hasImages, let image = UIPasteboard.general.image {
            onPasteImage?(image)
        } else {
            super.paste(sender)
        }
    }

    // MARK: Showing pictures

    /// The width pictures are shown at: the text's width.
    var pictureWidth: CGFloat { max(120, bounds.width - textContainerInset.left - textContainerInset.right) }

    /// A picture's size in the note: the text's width, at most 420 pt tall.
    static func pictureSize(for image: UIImage, width: CGFloat) -> CGSize {
        guard image.size.width > 0, image.size.height > 0 else { return CGSize(width: width, height: 200) }
        let height = width * image.size.height / image.size.width
        return height <= 420 ? CGSize(width: width, height: height)
            : CGSize(width: width * 420 / height, height: 420)
    }

    /// Puts each picture over its line (the line is as tall as the picture; see restyle).
    func updatePictures() {
        let lines = NoteImageText.images(in: text ?? "")
        while pictures.count < lines.count {
            let view = UIImageView()
            view.contentMode = .scaleAspectFill
            view.clipsToBounds = true
            view.layer.cornerRadius = 12
            view.layer.cornerCurve = .continuous
            // Touch and hold a picture: Copy or Delete.
            view.isUserInteractionEnabled = true
            view.addInteraction(UIContextMenuInteraction(delegate: self))
            view.tag = pictures.count
            addSubview(view)
            pictures.append(view)
        }
        for (index, view) in pictures.enumerated() {
            guard index < lines.count,
                  let image = NoteImageStore.image(lines[index].id),
                  let top = lineTop(atOffset: lines[index].range.location) else {
                view.isHidden = true
                continue
            }
            view.image = image
            let size = Self.pictureSize(for: image, width: pictureWidth)
            view.frame = CGRect(x: textContainerInset.left, y: top + 4, width: size.width, height: size.height)
            view.isHidden = false
        }
    }

    /// The top (in this view's coordinates) of the line that starts at `offset`.
    private func lineTop(atOffset offset: Int) -> CGFloat? {
        guard let layout = textLayoutManager,
              let content = layout.textContentManager,
              let location = content.location(content.documentRange.location, offsetBy: offset) else { return nil }
        layout.ensureLayout(for: NSTextRange(location: location))
        guard let fragment = layout.textLayoutFragment(for: location) else { return nil }
        return fragment.layoutFragmentFrame.minY + textContainerInset.top
    }

    /// Puts a circle (or a filled orange checkmark) over each checklist item's box.
    func updateCircles() {
        let text = self.text ?? ""
        let items = NoteChecklist.lines(in: text).filter { $0.kind == .unchecked || $0.kind == .checked }
        while circles.count < items.count {
            let image = UIImageView()
            image.contentMode = .scaleAspectFit
            image.isUserInteractionEnabled = false
            addSubview(image)
            circles.append(image)
        }
        let size = Self.circleSize(for: font ?? UIFont.preferredFont(forTextStyle: .body))
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: size * 0.9, weight: .regular)
        for (index, circle) in circles.enumerated() {
            guard index < items.count,
                  let start = position(from: beginningOfDocument, offset: items[index].range.location),
                  let end = position(from: start, offset: 1),
                  let range = textRange(from: start, to: end) else {
                circle.isHidden = true
                continue
            }
            let box = firstRect(for: range)
            guard !box.isNull, !box.isInfinite else { circle.isHidden = true; continue }
            let checked = items[index].kind == .checked
            circle.image = UIImage(systemName: checked ? "checkmark.circle.fill" : "circle", withConfiguration: symbolConfig)
            circle.tintColor = checked ? .systemOrange : .secondaryLabel
            // Center on the text's capital letters (from the line's baseline), not on the box
            // character's line box: ☐ comes from a symbol font with a taller line.
            let capHeight = (font ?? UIFont.preferredFont(forTextStyle: .body)).capHeight
            let centerY = baseline(atOffset: items[index].range.location).map { $0 - capHeight / 2 } ?? box.midY
            circle.frame = CGRect(x: box.minX, y: centerY - size / 2, width: size, height: size)
            circle.isHidden = false
        }
    }

    /// The baseline (in this view's coordinates) of the line that starts at `offset`.
    private func baseline(atOffset offset: Int) -> CGFloat? {
        guard let layout = textLayoutManager,
              let content = layout.textContentManager,
              let location = content.location(content.documentRange.location, offsetBy: offset) else { return nil }
        layout.ensureLayout(for: NSTextRange(location: location))
        guard let fragment = layout.textLayoutFragment(for: location),
              let line = fragment.textLineFragments.first else { return nil }
        return fragment.layoutFragmentFrame.minY + line.typographicBounds.minY + line.glyphOrigin.y
            + textContainerInset.top
    }
}

struct NoteBodyEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var isEditing: Bool
    let commands: NoteEditorCommands

    func makeUIView(context: Context) -> UITextView {
        let view = ChecklistTextView()
        view.backgroundColor = .clear
        view.font = Coordinator.bodyFont
        view.adjustsFontForContentSizeCategory = true
        view.textContainer.lineFragmentPadding = 0
        // Room at the bottom so the floating buttons never cover the last lines.
        // 20 pt side margins inside the text view (not around it), so the scroll bar is at the edge.
        view.textContainerInset = UIEdgeInsets(top: 8, left: 20, bottom: 140, right: 20)
        view.keyboardDismissMode = .interactive
        view.alwaysBounceVertical = true
        view.delegate = context.coordinator

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = true
        view.addGestureRecognizer(tap)

        context.coordinator.textView = view
        commands.coordinator = context.coordinator
        view.onPasteImage = { [weak coordinator = context.coordinator] image in coordinator?.pasteImage(image) }
        view.onWidthChange = { [weak coordinator = context.coordinator] in coordinator?.restyle() }
        view.onDeletePicture = { [weak coordinator = context.coordinator] index in coordinator?.deletePicture(at: index) }
        view.onCopySection = { [weak coordinator = context.coordinator] index in coordinator?.copySection(at: index) }
        view.onDeleteSection = { [weak coordinator = context.coordinator] index in coordinator?.deleteSection(at: index) }
        view.installSectionSwipe()
        view.text = text
        context.coordinator.restyle()
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        commands.coordinator = context.coordinator
        if view.text != text {
            // Changed elsewhere (Clear, Undo, another window).
            view.text = text
            context.coordinator.restyle()
        }
        if isEditing, !view.isFirstResponder {
            DispatchQueue.main.async { view.becomeFirstResponder() }
        } else if !isEditing, view.isFirstResponder {
            DispatchQueue.main.async { view.resignFirstResponder() }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: NoteBodyEditor
        weak var textView: UITextView?
        /// Where the cursor was, to tell which way it's moving past a section's hidden fences.
        private var lastCaret: Int?
        /// Set while the text is replaced in code: the selection jumps around (to the end, then to
        /// the new caret) and must not be "corrected".
        private var isReplacing = false
        /// Where a space or Return was just typed: an address right before it becomes a link.
        private var linkCheckAt: Int?

        static var bodyFont: UIFont { .preferredFont(forTextStyle: .body) }

        init(parent: NoteBodyEditor) { self.parent = parent }

        // MARK: Editing

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isEditing { parent.isEditing = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            // An address typed last (no space after it) becomes a link when you're done.
            let caret = textView.selectedRange.location
            if let result = LinkText.linkifyAddress(endingAt: caret, in: textView.text ?? "") {
                replace(with: result.text, caret: caret + result.growth, scroll: false)
            }
            if parent.isEditing { parent.isEditing = false }
        }

        /// The cursor never rests on a picture's (hidden) line: it moves to the line below (or the
        /// end of the line above, at the picture's start), so typing never lands inside a picture.
        func textViewDidChangeSelection(_ textView: UITextView) {
            let selection = textView.selectedRange
            defer {
                lastCaret = textView.selectedRange.location
                textView.setNeedsLayout() // a section's border shows when it's selected
            }
            guard !isReplacing, selection.length == 0, textView.markedTextRange == nil else { return }
            let text = textView.text ?? ""
            // Nor on a section's hidden "```" lines.
            if let move = NoteSections.caret(selection.location, previous: lastCaret, in: text) {
                if move.needsLine {
                    DispatchQueue.main.async { [weak self, weak textView] in
                        // Only if nothing has moved since.
                        guard let self, let textView, textView.text == text, textView.selectedRange == selection else { return }
                        self.replace(with: text + "\n", caret: (text as NSString).length + 1)
                    }
                } else {
                    textView.selectedRange = NSRange(location: move.caret, length: 0)
                }
                return
            }
            // Nor inside a link (it's one piece: the word "link").
            if let caret = LinkText.caret(selection.location, previous: lastCaret, in: text) {
                textView.selectedRange = NSRange(location: caret, length: 0)
                return
            }
            guard let line = NoteImageText.images(in: text).first(where: {
                selection.location >= $0.range.location && selection.location <= NSMaxRange($0.range)
            })?.range else { return }
            let ns = text as NSString
            if selection.location == line.location, line.location > 0 {
                textView.selectedRange = NSRange(location: line.location - 1, length: 0)
            } else if NSMaxRange(line) < ns.length {
                textView.selectedRange = NSRange(location: NSMaxRange(line) + 1, length: 0)
            } else {
                // The picture is last: give it a line below to type on.
                DispatchQueue.main.async { [weak self] in self?.replace(with: text + "\n", caret: ns.length + 1) }
            }
        }

        /// Delete on a picture's menu.
        func deletePicture(at index: Int) {
            guard let textView else { return }
            let text = textView.text ?? ""
            let pictures = NoteImageText.images(in: text)
            guard index < pictures.count else { return }
            let range = NoteImageText.expandedDeletion(pictures[index].range, in: text) ?? pictures[index].range
            replace(with: (text as NSString).replacingCharacters(in: range, with: ""), caret: range.location)
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            // Don't touch styling while a multi-stage keyboard (e.g. Japanese) is composing.
            guard textView.markedTextRange == nil else { return }
            if linkTypedAddress() { return }
            restyle()
        }

        /// A space or Return just typed after a web address makes it a link. True if it did.
        @discardableResult
        private func linkTypedAddress() -> Bool {
            guard let at = linkCheckAt, let textView else { return false }
            linkCheckAt = nil
            guard let result = LinkText.linkifyAddress(endingAt: at, in: textView.text ?? "") else { return false }
            replace(with: result.text, caret: textView.selectedRange.location + result.growth)
            return true
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            let text = textView.text ?? ""
            // Copyable sections stay whole: Backspace at one's edge selects it, Delete then removes it.
            if textView.markedTextRange == nil, let edit = NoteSections.edit(in: text, range: range, replacement: replacement) {
                switch edit {
                case .replace(let newText, let caret):
                    replace(with: newText, caret: caret)
                case .select(let whole):
                    textView.selectedRange = whole
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                return false
            }
            // A picture is deleted whole (its hidden "[image:…]" line), never a few characters of it.
            if replacement.isEmpty, let expanded = NoteImageText.expandedDeletion(range, in: text), expanded != range {
                replace(with: (text as NSString).replacingCharacters(in: expanded, with: ""), caret: expanded.location)
                return false
            }
            // Typing on a picture's line goes on a line of its own, below it (or above, at its start).
            if !replacement.isEmpty, range.length == 0,
               let line = NoteImageText.images(in: text).first(where: { range.location >= $0.range.location && range.location <= NSMaxRange($0.range) })?.range {
                let ns = text as NSString
                if range.location == line.location {
                    let insert = replacement == "\n" ? "\n" : replacement + "\n"
                    replace(with: ns.replacingCharacters(in: NSRange(location: line.location, length: 0), with: insert),
                            caret: line.location + (insert as NSString).length - 1)
                } else if NSMaxRange(line) < ns.length {
                    let at = NSMaxRange(line) + 1
                    replace(with: ns.replacingCharacters(in: NSRange(location: at, length: 0), with: replacement),
                            caret: at + (replacement as NSString).length)
                } else {
                    let newText = text + "\n" + (replacement == "\n" ? "" : replacement)
                    replace(with: newText, caret: (newText as NSString).length)
                }
                return false
            }
            // Links are one piece (deleting into one takes it all), and a pasted address becomes a link.
            if textView.markedTextRange == nil, let result = LinkText.edit(in: text, range: range, replacement: replacement) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            if range.length == 0, [" ", "\n", "\t"].contains(replacement) { linkCheckAt = range.location }
            // Backspace on a checkbox, bullet or number removes it whole.
            if replacement.isEmpty, textView.markedTextRange == nil, let result = NoteChecklist.backspace(in: text, range: range) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            // Typing "/section" makes a section.
            if !replacement.isEmpty, textView.markedTextRange == nil,
               let result = NoteSections.slashCommand(in: (text as NSString).replacingCharacters(in: range, with: replacement),
                                                      caret: range.location + (replacement as NSString).length) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            guard range.length == 0 else { return true }
            if replacement == "\n", let result = NoteSections.handleReturn(in: text, at: range.location) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            if replacement == "\n", let result = NoteChecklist.handleReturn(in: textView.text, at: range.location) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            if let result = NoteChecklist.autoBullet(in: textView.text, at: range.location, typing: replacement) {
                replace(with: result.text, caret: result.caret)
                return false
            }
            return true
        }

        /// Make Link on selected text; Open, Copy and Remove Link on a link.
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            let extra = LinkEditing.menuItems(for: range, in: textView) { [weak self] text, caret in
                self?.replace(with: text, caret: caret)
            }
            return extra.isEmpty ? nil : UIMenu(children: extra + suggestedActions)
        }

        /// Paste: the picture is saved and goes on a line of its own at the cursor.
        func pasteImage(_ image: UIImage) {
            guard let textView, let id = NoteImageStore.save(image) else { return }
            var text = textView.text ?? ""
            let selection = textView.selectedRange
            if selection.length > 0 { text = (text as NSString).replacingCharacters(in: selection, with: "") }
            let result = NoteImageText.inserting(id, into: text, at: selection.location)
            replace(with: result.text, caret: result.caret)
        }

        func toggleList(_ style: NoteChecklist.ListStyle) {
            guard let textView else { return }
            var selection = textView.selectedRange
            var base = textView.text ?? ""
            if !textView.isFirstResponder {
                // Not typing: start the list on a new line at the end.
                let length = (base as NSString).length
                if !base.isEmpty, !base.hasSuffix("\n") { base += "\n" }
                selection = NSRange(location: max(length, (base as NSString).length), length: 0)
            }
            let result = NoteChecklist.toggleList(style, in: base, selection: selection)
            replace(with: result.text, caret: result.selection.location)
            if !textView.isFirstResponder { textView.becomeFirstResponder() }
        }

        func toggleSection() {
            guard let textView else { return }
            var selection = textView.selectedRange
            var base = textView.text ?? ""
            if !textView.isFirstResponder {
                // Not typing: start the section on a new line at the end.
                if !base.isEmpty, !base.hasSuffix("\n") { base += "\n" }
                selection = NSRange(location: (base as NSString).length, length: 0)
            }
            let result = NoteSections.toggle(in: base, selection: selection)
            replace(with: result.text, caret: result.caret)
            if !textView.isFirstResponder { textView.becomeFirstResponder() }
        }

        /// A section's copy button: just the text inside it.
        func copySection(at index: Int) {
            let text = textView?.text ?? ""
            let sections = NoteSections.sections(in: text)
            guard index < sections.count else { return }
            UIPasteboard.general.string = NoteSections.copyText(of: sections[index], in: text)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }

        /// Swiping a section away (Undo brings it back).
        func deleteSection(at index: Int) {
            let text = textView?.text ?? ""
            let sections = NoteSections.sections(in: text)
            guard index < sections.count else { return }
            let result = NoteSections.removing(sections[index], in: text)
            replace(with: result.text, caret: result.caret, scroll: false)
        }

        /// Tapping a section's border area (not its text) selects the whole section, so Delete
        /// removes it (on the Mac, click it and press Delete).
        func selectSection(at index: Int) {
            guard let textView else { return }
            let sections = NoteSections.sections(in: textView.text ?? "")
            guard index < sections.count else { return }
            if !textView.isFirstResponder { textView.becomeFirstResponder() }
            textView.selectedRange = sections[index].whole
            UISelectionFeedbackGenerator().selectionChanged()
        }

        func editFirstLine() {
            guard let textView else { return }
            textView.selectedRange = NSRange(location: NoteChecklist.firstLineCaret(in: textView.text ?? ""), length: 0)
            if !textView.isFirstResponder { textView.becomeFirstResponder() }
            textView.scrollRangeToVisible(textView.selectedRange)
        }

        // MARK: Dictation

        /// Where the current stretch of spoken text is, and the whole text right after the last
        /// update (to notice edits made some other way).
        private var dictationRange: NSRange?
        private var dictationExpected: String?

        func beginDictation() {
            guard let textView else { return }
            let text = textView.text ?? ""
            if let range = dictationRange, dictationExpected == text {
                dictationRange = NSRange(location: range.location + range.length, length: 0)
                return
            }
            let anchor = NoteDictation.anchor(in: text, selection: textView.isFirstResponder ? textView.selectedRange : nil)
            if anchor.text != text { replace(with: anchor.text, caret: anchor.range.location, checkLinks: false) }
            dictationRange = anchor.range
            dictationExpected = textView.text
        }

        func dictate(_ spoken: String) -> Bool {
            guard let textView, let range = dictationRange, textView.text == dictationExpected else {
                endDictation()
                return false
            }
            let result = NoteDictation.insert(spoken, into: textView.text ?? "", replacing: range)
            dictationRange = result.range
            replace(with: result.text, caret: result.range.location + result.range.length, checkLinks: false)
            dictationExpected = textView.text
            return true
        }

        func endDictation() {
            dictationRange = nil
            dictationExpected = nil
        }

        private func replace(with newText: String, caret: Int, scroll: Bool = true, checkLinks: Bool = true) {
            guard let textView else { return }
            isReplacing = true
            textView.text = newText
            textView.selectedRange = NSRange(location: min(caret, (newText as NSString).length), length: 0)
            isReplacing = false
            lastCaret = textView.selectedRange.location
            parent.text = newText
            // Return after an address (which a list may have handled) makes it a link too.
            if checkLinks, linkTypedAddress() { return }
            restyle()
            if scroll { textView.scrollRangeToVisible(textView.selectedRange) }
        }

        // MARK: Tapping a box

        /// Only taps on a checklist box, a link or a section's border are ours; everything else is normal
        /// text editing.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let textView else { return false }
            let point = touch.location(in: textView)
            if (textView as? ChecklistTextView)?.sectionEdge(at: point) != nil { return true }
            if LinkEditing.link(at: point, in: textView) != nil { return true }
            return boxLine(at: point, in: textView) != nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { false }

        /// A tap on a box must reach us before the text view's own taps (which would just move the
        /// cursor or start editing). Elsewhere we decline the touch, so they work as usual.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view === textView
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            if let textView = textView as? ChecklistTextView,
               let section = textView.sectionEdge(at: recognizer.location(in: textView)) {
                selectSection(at: section)
                return
            }
            // Tapping a link opens it.
            if let textView, let link = LinkEditing.link(at: recognizer.location(in: textView), in: textView) {
                LinkEditing.open(link)
                return
            }
            guard let textView, let lineStart = boxLine(at: recognizer.location(in: textView), in: textView),
                  let newText = NoteChecklist.toggleItem(in: textView.text, at: lineStart) else { return }
            Analytics.tap(.editorCheckbox)
            let selection = textView.selectedRange
            textView.text = newText
            textView.selectedRange = selection // same length, so the cursor stays put
            parent.text = newText
            restyle()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        /// The start of the checklist line whose box is at `point`, if any.
        private func boxLine(at point: CGPoint, in textView: UITextView) -> Int? {
            guard let position = textView.closestPosition(to: point) else { return nil }
            let index = textView.offset(from: textView.beginningOfDocument, to: position)
            let text = textView.text ?? ""
            let line = NoteChecklist.lineRange(in: text, at: index)
            let kind = NoteChecklist.kind(of: (text as NSString).substring(with: line))
            guard kind == .unchecked || kind == .checked,
                  let afterBox = textView.position(from: textView.beginningOfDocument, offset: line.location + NoteChecklist.prefixLength)
            else { return nil }
            let lineRect = textView.caretRect(for: afterBox)
            // The box itself (with some room around it): left of the item's text, on that line.
            guard point.x <= lineRect.minX + 10, point.y >= lineRect.minY - 8, point.y <= lineRect.maxY + 8 else { return nil }
            return line.location
        }

        // MARK: Styling

        /// Orange boxes; done items struck through in gray. Styles in place, so the cursor and
        /// scroll position don't move.
        func restyle() {
            guard let textView else { return }
            let storage = textView.textStorage
            let text = textView.text ?? ""
            let font = Self.bodyFont
            // The hidden box character is tiny (so its line is exactly as tall as the text, and the
            // text sits centered like any other line) and spaced out to make room for the circle.
            let boxFont = UIFont.systemFont(ofSize: 2)
            let boxRoom = ChecklistTextView.circleSize(for: font) - 1.5
            storage.beginEditing()
            storage.setAttributes([.font: font, .foregroundColor: UIColor.label], range: NSRange(location: 0, length: storage.length))
            for line in NoteChecklist.lines(in: text) where line.kind == .unchecked || line.kind == .checked {
                // The box character is invisible: a round checkbox is drawn over it.
                storage.addAttributes([.foregroundColor: UIColor.clear, .font: boxFont, .kern: boxRoom],
                                      range: NSRange(location: line.range.location, length: 1))
                if line.kind == .checked, line.range.length > NoteChecklist.prefixLength {
                    storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                           .foregroundColor: UIColor.secondaryLabel],
                                          range: NSRange(location: line.range.location + NoteChecklist.prefixLength,
                                                         length: line.range.length - NoteChecklist.prefixLength))
                }
            }
            // Copyable sections: the "```" lines are hidden and short (the padding inside the
            // border), and the text is inset, with room on the right for the copy button.
            let length = (text as NSString).length
            for section in NoteSections.sections(in: text) {
                let fenceStyle = NSMutableParagraphStyle()
                fenceStyle.minimumLineHeight = ChecklistTextView.sectionFenceHeight
                fenceStyle.maximumLineHeight = ChecklistTextView.sectionFenceHeight
                let hidden: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.clear, .font: UIFont.systemFont(ofSize: 2),
                                                              .paragraphStyle: fenceStyle]
                storage.addAttributes(hidden, range: NSRange(location: section.open.location, length: min(section.open.length + 1, length - section.open.location)))
                storage.addAttributes(hidden, range: NSRange(location: section.close.location, length: min(section.close.length + 1, length - section.close.location)))
                let contentStyle = NSMutableParagraphStyle()
                contentStyle.firstLineHeadIndent = ChecklistTextView.sectionTextInset
                contentStyle.headIndent = ChecklistTextView.sectionTextInset
                contentStyle.tailIndent = -ChecklistTextView.sectionButtonRoom
                let contentEnd = section.close.location
                if contentEnd > section.content.location {
                    storage.addAttribute(.paragraphStyle, value: contentStyle,
                                         range: NSRange(location: section.content.location, length: contentEnd - section.content.location))
                }
            }
            // Links: just the word "link", in blue.
            LinkEditing.style(storage, text: text)
            // Picture lines: their "[image:…]" text is hidden and the line is as tall as the
            // picture drawn over it.
            if let checklistView = textView as? ChecklistTextView {
                for picture in NoteImageText.images(in: text) {
                    guard let image = NoteImageStore.image(picture.id) else { continue }
                    let height = ChecklistTextView.pictureSize(for: image, width: checklistView.pictureWidth).height + 8
                    let style = NSMutableParagraphStyle()
                    style.minimumLineHeight = height
                    style.maximumLineHeight = height
                    storage.addAttributes([.foregroundColor: UIColor.clear, .font: UIFont.systemFont(ofSize: 2),
                                           .paragraphStyle: style], range: picture.range)
                }
            }
            storage.endEditing()
            textView.typingAttributes = [.font: font, .foregroundColor: UIColor.label]
            (textView as? ChecklistTextView)?.setNeedsLayout() // move the round checkboxes
        }
    }
}

// MARK: - Picture menu

extension ChecklistTextView: UIContextMenuInteractionDelegate {
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard let view = interaction.view as? UIImageView, let image = view.image else { return nil }
        let index = view.tag
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(children: [
                UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                    Analytics.tap(.editorCopyPicture)
                    UIPasteboard.general.image = image
                },
                UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                    Analytics.tap(.editorDeletePicture)
                    self?.onDeletePicture?(index)
                },
            ])
        }
    }
}

// MARK: - Swiping a section away

/// Starts the swipe only for a sideways, leftward drag that begins on a copyable section.
private final class SectionSwipeDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var view: ChecklistTextView?

    init(view: ChecklistTextView) { self.view = view }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let pan = recognizer as? UIPanGestureRecognizer, let view else { return false }
        let velocity = pan.velocity(in: view)
        guard velocity.x < 0, abs(velocity.x) > abs(velocity.y) * 1.5 else { return false }
        let translation = pan.translation(in: view)
        let location = pan.location(in: view)
        let start = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
        return view.sectionIndex(at: start) != nil || view.sectionIndex(at: location) != nil
    }
}
