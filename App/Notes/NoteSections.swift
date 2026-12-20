import Foundation

/// Copyable sections in a note: the lines between two "```" lines. The editor draws each as a
/// rounded box with a copy button (the "```" lines are hidden), and keeps the two fence lines whole:
/// a section is removed all at once (swipe it, or select it and press Delete), never half of it.
/// The fences stay in the note's text, so copying a whole note or exporting it reads like Markdown.
enum NoteSections {
    static let fence = "```"

    struct Section: Equatable {
        /// The opening "```" line (without its line break).
        var open: NSRange
        /// The closing "```" line.
        var close: NSRange
        /// The text between the fences (no line break at either end); may be empty.
        var content: NSRange
        /// From the opening fence's start to the closing fence's end.
        var whole: NSRange { NSRange(location: open.location, length: NSMaxRange(close) - open.location) }
    }

    static func isFence(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces) == fence }

    /// Every section, in order. Fences pair up from the top; a lone "```" is just text.
    static func sections(in text: String) -> [Section] {
        guard text.contains(fence) else { return [] }
        let ns = text as NSString
        var result: [Section] = []
        var open: NSRange?
        for line in NoteChecklist.lines(in: text) where isFence(ns.substring(with: line.range)) {
            if let start = open {
                let contentStart = NSMaxRange(start) + 1
                let content = NSRange(location: min(contentStart, line.range.location),
                                      length: max(0, line.range.location - 1 - contentStart))
                result.append(Section(open: start, close: line.range, content: content))
                open = nil
            } else {
                open = line.range
            }
        }
        return result
    }

    /// The text to copy from a section (pictures read as "[Image]").
    static func copyText(of section: Section, in text: String) -> String {
        LinkText.expanded(NoteImageText.readable((text as NSString).substring(with: section.content)))
    }

    /// The indices of the fence lines (of `text.components(separatedBy: "\n")`), for leaving them
    /// out of previews and copies.
    static func fenceLineIndices(_ lines: [String]) -> Set<Int> {
        var result = Set<Int>()
        var open: Int?
        for (index, line) in lines.enumerated() where isFence(line) {
            if let start = open {
                result.insert(start)
                result.insert(index)
                open = nil
            } else {
                open = index
            }
        }
        return result
    }

    /// The section a location is in (its fences included), if any.
    static func section(containing location: Int, in text: String) -> Section? {
        sections(in: text).first { location >= $0.open.location && location <= NSMaxRange($0.close) }
    }

    // MARK: Making and removing

    /// The section button: inside a section, turns it back into plain lines; with lines selected,
    /// puts them in a section; otherwise starts an empty section on the cursor's line (if it's
    /// empty) or just below it. Returns the new text and where the cursor goes.
    static func toggle(in text: String, selection: NSRange) -> (text: String, caret: Int) {
        let ns = text as NSString
        if let section = section(containing: selection.location, in: text) {
            return unwrapping(section, in: text)
        }
        if selection.length > 0 {
            let first = NoteChecklist.lineRange(in: text, at: selection.location)
            // A selection ending right after a line break doesn't include the next line.
            var endLocation = NSMaxRange(selection)
            if endLocation > selection.location, ns.character(at: endLocation - 1) == 10 { endLocation -= 1 }
            let last = NoteChecklist.lineRange(in: text, at: endLocation)
            let end = NSMaxRange(last)
            let body = ns.substring(with: NSRange(location: first.location, length: end - first.location))
            let wrapped = fence + "\n" + body + "\n" + fence
            let newText = ns.replacingCharacters(in: NSRange(location: first.location, length: end - first.location), with: wrapped)
            return (newText, first.location + (fence as NSString).length + 1 + (body as NSString).length)
        }
        let line = NoteChecklist.lineRange(in: text, at: selection.location)
        let empty = fence + "\n\n" + fence
        if line.length == 0 {
            let newText = ns.replacingCharacters(in: line, with: empty)
            return (newText, line.location + (fence as NSString).length + 1)
        }
        let insert = "\n" + empty
        let newText = ns.replacingCharacters(in: NSRange(location: NSMaxRange(line), length: 0), with: insert)
        return (newText, NSMaxRange(line) + 1 + (fence as NSString).length + 1)
    }

    /// Removes a section and everything in it (and one line break, so no blank line is left).
    static func removing(_ section: Section, in text: String) -> (text: String, caret: Int) {
        let ns = text as NSString
        let range = withLineBreak(section.whole, in: ns)
        return (ns.replacingCharacters(in: range, with: ""), min(range.location, ns.length - range.length))
    }

    /// Takes the fences away, keeping what was in the section.
    static func unwrapping(_ section: Section, in text: String) -> (text: String, caret: Int) {
        let ns = text as NSString
        let content = ns.substring(with: section.content)
        let newText = ns.replacingCharacters(in: section.whole, with: content)
        return (newText, section.open.location + (content as NSString).length)
    }

    /// `range` plus the line break after it (or before it, at the end of the text).
    private static func withLineBreak(_ range: NSRange, in ns: NSString) -> NSRange {
        if NSMaxRange(range) < ns.length { return NSRange(location: range.location, length: range.length + 1) }
        if range.location > 0 { return NSRange(location: range.location - 1, length: range.length + 1) }
        return range
    }

    // MARK: Typing

    /// Typing this makes a section (at the start of a line or after a space).
    static let command = "/section"

    /// After typing "/section": the command goes and a section takes its place (on its line if
    /// the line is otherwise empty, else just below), with the cursor inside. `text` is the text
    /// with the typing done; `caret` is just after it. Nil when the text before the cursor isn't the
    /// command, or the cursor is already in a section.
    static func slashCommand(in text: String, caret: Int) -> (text: String, caret: Int)? {
        let ns = text as NSString
        let length = (command as NSString).length
        guard caret >= length, caret <= ns.length else { return nil }
        var start = caret - length
        guard ns.substring(with: NSRange(location: start, length: length)).lowercased() == command else { return nil }
        // A whole word: nothing right before or after it.
        let isSpace: (unichar) -> Bool = { $0 == 10 || $0 == 32 || $0 == 9 }
        guard start == 0 || isSpace(ns.character(at: start - 1)), caret == ns.length || isSpace(ns.character(at: caret)) else { return nil }
        if start > 0, ns.character(at: start - 1) == 32 { start -= 1 } // and the space before it
        let without = ns.replacingCharacters(in: NSRange(location: start, length: caret - start), with: "")
        guard section(containing: start, in: without) == nil else { return nil }
        return toggle(in: without, selection: NSRange(location: start, length: 0))
    }

    enum Edit: Equatable {
        /// Make this change instead.
        case replace(text: String, caret: Int)
        /// Don't change anything; select this (a whole section, so the next Delete removes it).
        case select(NSRange)
    }

    /// Keeps sections whole while typing. Nil when the change doesn't touch a section's fences
    /// (so it goes ahead as typed).
    ///
    /// - Deleting a selection that holds whole sections removes them, with their line breaks.
    /// - Backspace at the start of a section (or of the line after it) selects the section; a
    ///   second Delete removes it. An empty section goes right away.
    /// - Typing can't land on a fence line: at the start of the closing fence it goes at the end
    ///   of the section's text; on the opening fence, at the start of it; after the closing fence,
    ///   on a new line below.
    static func edit(in text: String, range: NSRange, replacement: String) -> Edit? {
        let all = sections(in: text)
        guard !all.isEmpty else { return nil }
        let ns = text as NSString

        if range.length == 0 {
            guard !replacement.isEmpty else { return nil }
            for section in all {
                let open = section.open, close = section.close
                if range.location >= open.location, range.location <= NSMaxRange(open) {
                    let at = section.content.location
                    return .replace(text: ns.replacingCharacters(in: NSRange(location: at, length: 0), with: replacement),
                                    caret: at + (replacement as NSString).length)
                }
                if range.location == close.location, close.location > NSMaxRange(open) {
                    let at = close.location - 1
                    return .replace(text: ns.replacingCharacters(in: NSRange(location: at, length: 0), with: replacement),
                                    caret: at + (replacement as NSString).length)
                }
                if range.location > close.location, range.location <= NSMaxRange(close) {
                    let insert = "\n" + (replacement == "\n" ? "" : replacement)
                    let at = NSMaxRange(close)
                    return .replace(text: ns.replacingCharacters(in: NSRange(location: at, length: 0), with: insert),
                                    caret: at + (insert as NSString).length)
                }
            }
            return nil
        }

        // A change over a selection: which sections' fences (or the line breaks that hold them
        // in place) does it touch?
        let touched = all.filter { touchesFences($0, range, in: ns) }
        guard !touched.isEmpty else { return nil }
        let covered = touched.allSatisfy { NSIntersectionRange(range, $0.whole) == $0.whole }
        if covered {
            // Whole sections selected: they go, with a line break each so no blank line is left.
            var expanded = range
            for section in touched { expanded = NSUnionRange(expanded, section.whole) }
            if replacement.isEmpty { expanded = withLineBreak(expanded, in: ns) }
            let newText = ns.replacingCharacters(in: expanded, with: replacement)
            return .replace(text: newText, caret: expanded.location + (replacement as NSString).length)
        }
        // One key press next to a section (Backspace at its start or just after it).
        if range.length == 1, replacement.isEmpty, touched.count == 1, let section = touched.first {
            if section.content.length == 0 { let result = removing(section, in: text); return .replace(text: result.text, caret: result.caret) }
            return .select(section.whole)
        }
        // Part of a section and some text around it: select all of it first.
        var union = range
        for section in touched { union = NSUnionRange(union, section.whole) }
        return .select(union)
    }

    /// Whether `range` takes away any of a section's fence lines or the line breaks around them.
    private static func touchesFences(_ section: Section, _ range: NSRange, in ns: NSString) -> Bool {
        let open = section.open, close = section.close
        let openStart = open.location > 0 ? open.location - 1 : open.location
        let openGuard = NSRange(location: openStart, length: NSMaxRange(open) + 1 - openStart)
        let closeStart = max(NSMaxRange(open), close.location - 1)
        let closeEnd = min(ns.length, NSMaxRange(close) + 1)
        let closeGuard = NSRange(location: closeStart, length: closeEnd - closeStart)
        return NSIntersectionRange(range, openGuard).length > 0 || NSIntersectionRange(range, closeGuard).length > 0
    }

    /// Return in a section: on a line that's just "```" (not already a section) it makes an empty
    /// section; on an empty last line of a section it leaves the section, onto a new line below.
    static func handleReturn(in text: String, at location: Int) -> (text: String, caret: Int)? {
        let ns = text as NSString
        let line = NoteChecklist.lineRange(in: text, at: location)
        let all = sections(in: text)
        if location == NSMaxRange(line), isFence(ns.substring(with: line)),
           !all.contains(where: { $0.open == line || $0.close == line }) {
            let newText = ns.replacingCharacters(in: line, with: fence + "\n\n" + fence)
            return (newText, line.location + (fence as NSString).length + 1)
        }
        guard line.length == 0,
              let section = all.first(where: { NSMaxRange($0.content) == line.location && $0.content.length > 0 && line.location > $0.content.location })
        else { return nil }
        // Drop the empty line (and the break before it), then add a line after the section.
        var newText = ns.replacingCharacters(in: NSRange(location: line.location - 1, length: 1), with: "") as NSString
        let closeEnd = NSMaxRange(section.close) - 1
        newText = newText.replacingCharacters(in: NSRange(location: closeEnd, length: 0), with: "\n") as NSString
        return (newText as String, closeEnd + 1)
    }

    /// The cursor never rests on a (hidden) fence line. Moving forward it goes on into the section
    /// (or past it, onto the next line); moving back it goes to the end of the line before.
    /// `previous` is where the cursor was. `needsLine` means there's no line after the section yet:
    /// add one (a line break at the end) and put the cursor there.
    static func caret(_ location: Int, previous: Int?, in text: String) -> (caret: Int, needsLine: Bool)? {
        let ns = text as NSString
        for section in sections(in: text) {
            let open = section.open, close = section.close
            let forward = (previous ?? -1) < location
            if location >= open.location, location <= NSMaxRange(open) {
                if forward || open.location == 0 { return (section.content.location, false) }
                return (open.location - 1, false)
            }
            if location >= close.location, location <= NSMaxRange(close) {
                if !forward, close.location > NSMaxRange(open) { return (close.location - 1, false) }
                if NSMaxRange(close) < ns.length { return (NSMaxRange(close) + 1, false) }
                return (ns.length + 1, true)
            }
        }
        return nil
    }
}
