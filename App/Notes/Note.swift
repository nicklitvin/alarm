import Foundation

struct Note: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Pinned notes stay at the top in every sort order.
    var isPinned: Bool = false
    /// Position in the Manual order (lower = higher up).
    var sortIndex: Double = 0
    /// Set when the note is deleted: it stays in Recently Deleted for 30 days.
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }

    init(id: UUID = UUID(), title: String = "", body: String = "", createdAt: Date = Date(), updatedAt: Date = Date(),
         isPinned: Bool = false, sortIndex: Double = 0) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.sortIndex = sortIndex
    }

    // Tolerates fields added in later versions.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        // Older notes: newest first in Manual order until rearranged.
        sortIndex = try c.decodeIfPresent(Double.self, forKey: .sortIndex) ?? -createdAt.timeIntervalSince1970
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The title, or the first line of the body if there's no title.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let firstLine = LinkText.display(NoteImageText.readable(body)).split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return firstLine.isEmpty ? "New Note" : firstLine
    }

    /// Body text for the list, skipping a first line already used as the title.
    var preview: String {
        // Checklist boxes are left out; the list shows the checklist's progress instead.
        var lines = LinkText.display(NoteImageText.readable(body)).split(whereSeparator: \.isNewline)
            .map { line -> String in
                let text = String(line)
                let kind = NoteChecklist.kind(of: text)
                return (kind == .unchecked || kind == .checked ? String(text.dropFirst(NoteChecklist.prefixLength)) : text)
                    .trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !lines.isEmpty { lines.removeFirst() }
        return lines.joined(separator: " ")
    }

    /// What "Copy" puts on the clipboard (links written out as their addresses).
    var copyText: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = LinkText.expanded(NoteImageText.readable(body)).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return b }
        if b.isEmpty { return t }
        return "\(t)\n\n\(b)"
    }
}

/// How the Notes list is ordered (Notes settings).
enum NotesSort: String, CaseIterable, Identifiable, Sendable {
    case edited, created, title

    var id: String { rawValue }

    var name: String {
        switch self {
        case .edited: "Date Edited"
        case .created: "Date Created"
        case .title: "Title"
        }
    }

    /// Pinned notes first, then by this order.
    func sorted(_ notes: [Note]) -> [Note] {
        notes.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            switch self {
            case .edited:
                return a.updatedAt > b.updatedAt
            case .created:
                return a.createdAt > b.createdAt
            case .title:
                let order = a.displayTitle.localizedCaseInsensitiveCompare(b.displayTitle)
                return order != .orderedSame ? order == .orderedAscending : a.updatedAt > b.updatedAt
            }
        }
    }
}

/// Pictures in notes. A picture is saved as a file (`NoteImageStore`) and sits in the note's text as
/// a line of its own, "[image:<UUID>]". The editor hides that line and draws the picture over it
/// (like the round checkboxes over "☐"), so lists, Return and copying keep working on plain text.
enum NoteImageText {
    static func token(_ id: UUID) -> String { "[image:\(id.uuidString)]" }

    private static let prefix = "[image:"

    /// The picture on a line, if the line is exactly a picture token.
    static func imageID(inLine line: String) -> UUID? {
        guard line.hasPrefix(prefix), line.hasSuffix("]") else { return nil }
        return UUID(uuidString: String(line.dropFirst(prefix.count).dropLast()))
    }

    /// Every picture line (range without its line break) and its picture.
    static func images(in text: String) -> [(range: NSRange, id: UUID)] {
        guard text.contains(prefix) else { return [] }
        let ns = text as NSString
        return NoteChecklist.lines(in: text).compactMap { line in
            imageID(inLine: ns.substring(with: line.range)).map { (line.range, $0) }
        }
    }

    static func ids(in text: String) -> Set<UUID> { Set(images(in: text).map(\.id)) }

    /// Pasting a picture at `location`: it goes on a line of its own, and the cursor ends up on the
    /// line below it, ready to keep writing.
    static func inserting(_ id: UUID, into text: String, at location: Int) -> (text: String, caret: Int) {
        let ns = text as NSString
        let location = max(0, min(location, ns.length))
        let before = location > 0 && ns.character(at: location - 1) != 10 ? "\n" : ""
        let after = location < ns.length && ns.character(at: location) == 10 ? "" : "\n"
        let insert = before + token(id) + after
        let newText = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: insert)
        let caret = location + (before as NSString).length + (token(id) as NSString).length + 1
        return (newText, min(caret, (newText as NSString).length))
    }

    /// Deleting next to or inside a picture removes the whole picture line (and one line break),
    /// never just part of it. Nil when the deletion doesn't touch a picture.
    static func expandedDeletion(_ range: NSRange, in text: String) -> NSRange? {
        let ns = text as NSString
        var result: NSRange?
        for image in images(in: text) {
            let line = image.range
            let hasBreakAfter = NSMaxRange(line) < ns.length
            // The line plus its line break (after it, or before it for the last line).
            let whole = hasBreakAfter
                ? NSRange(location: line.location, length: line.length + 1)
                : NSRange(location: max(0, line.location - 1), length: line.length + (line.location > 0 ? 1 : 0))
            let touchesLine = NSIntersectionRange(range, line).length > 0
                || (range.length == 0 && range.location > line.location && range.location <= NSMaxRange(line))
            // Backspace at the start of the line below deletes the break right after the picture.
            let deletesBreakAfter = hasBreakAfter && NSIntersectionRange(range, NSRange(location: NSMaxRange(line), length: 1)).length > 0
            guard touchesLine || deletesBreakAfter else { continue }
            result = NSUnionRange(result ?? range, whole)
        }
        return result
    }

    /// The picture line the cursor is inside (typing there would break it), if any.
    static func imageLine(containing location: Int, in text: String) -> NSRange? {
        images(in: text).first { location > $0.range.location && location <= NSMaxRange($0.range) }?.range
    }

    /// For previews, search and copying: "[Image]" instead of the file's ID, and without
    /// copyable sections' "```" lines.
    static func readable(_ text: String) -> String {
        guard text.contains(prefix) || text.contains(NoteSections.fence) else { return text }
        let lines = text.components(separatedBy: "\n")
        let fences = NoteSections.fenceLineIndices(lines)
        return lines.enumerated()
            .compactMap { index, line in fences.contains(index) ? nil : imageID(inLine: line) == nil ? line : "[Image]" }
            .joined(separator: "\n")
    }
}

/// Searching notes. Matches ignore case and accents. If no note matches exactly, small typos are
/// forgiven: each word of the search may be a letter off (two for long words). Each result comes
/// with the text around the match, for the list, and where to highlight it.
enum NoteSearch {
    struct Hit: Equatable {
        /// The note's text around the match ("…pick up the parcel at noon…").
        var snippet: String
        /// The match within `snippet`.
        var highlight: NSRange?
        /// The match within the title, when the title matched.
        var titleHighlight: NSRange?
    }

    /// A note's body as one line of plain text: list markers and pictures left out.
    static func searchableBody(_ note: Note) -> String {
        LinkText.expanded(NoteImageText.readable(note.body)).components(separatedBy: "\n").map { line in
            String(line.dropFirst(NoteChecklist.prefixLength(of: line))).trimmingCharacters(in: .whitespaces)
        }
        .filter { !$0.isEmpty && $0 != "[Image]" }
        .joined(separator: " · ")
    }

    /// Notes matching `query`, in the order given, each with its preview. Exact matches only, unless
    /// no note matches exactly: then small typos count.
    static func search(_ notes: [Note], query: String) -> [(note: Note, hit: Hit)] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let exact = notes.compactMap { note in hit(for: note, query: query, fuzzy: false).map { (note, $0) } }
        if !exact.isEmpty { return exact }
        return notes.compactMap { note in hit(for: note, query: query, fuzzy: true).map { (note, $0) } }
    }

    static func hit(for note: Note, query: String, fuzzy: Bool) -> Hit? {
        let body = searchableBody(note)
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let find = { (text: String) in fuzzy ? fuzzyRange(of: query, in: text) : exactRange(of: query, in: text) }
        let titleRange = title.isEmpty ? nil : find(title)
        if let range = find(body) {
            var hit = snippet(body, around: range)
            hit.titleHighlight = titleRange
            return hit
        }
        guard let titleRange else { return nil }
        return Hit(snippet: note.preview, highlight: nil, titleHighlight: titleRange)
    }

    static func exactRange(of query: String, in text: String) -> NSRange? {
        let range = (text as NSString).range(of: query, options: [.caseInsensitive, .diacriticInsensitive])
        return range.location == NSNotFound ? nil : range
    }

    /// Every word of `query` close to some word of `text` (one letter off for words of 4 to 6
    /// letters, two for longer ones; short words must match). The first word's match is returned.
    static func fuzzyRange(of query: String, in text: String) -> NSRange? {
        let words = Self.words(in: text)
        var first: NSRange?
        for queryWord in Self.words(in: query) {
            let q = fold(queryWord.text)
            let allowed = q.count <= 3 ? 0 : q.count <= 6 ? 1 : 2
            guard let match = words.first(where: { word in
                let w = fold(word.text)
                return w.hasPrefix(q) || distance(q, w, limit: allowed) <= allowed
                    || (w.count > q.count && distance(q, String(w.prefix(q.count)), limit: allowed) <= allowed)
            }) else { return nil }
            if first == nil { first = match.range }
        }
        return first
    }

    /// The text around `range`: about 25 characters before and 60 after, at word boundaries.
    static func snippet(_ text: String, around range: NSRange, before: Int = 25, after: Int = 60) -> Hit {
        let ns = text as NSString
        var start = max(0, range.location - before)
        var end = min(ns.length, NSMaxRange(range) + after)
        if start > 0, let space = (ns.substring(with: NSRange(location: start, length: range.location - start)) as NSString)
            .range(of: " ").location as Int?, space != NSNotFound {
            start += space + 1
        }
        if end < ns.length {
            let tail = ns.substring(with: NSRange(location: NSMaxRange(range), length: end - NSMaxRange(range))) as NSString
            let space = tail.range(of: " ", options: .backwards).location
            if space != NSNotFound { end = NSMaxRange(range) + space }
        }
        let prefix = start > 0 ? "…" : "", suffix = end < ns.length ? "…" : ""
        let body = ns.substring(with: NSRange(location: start, length: end - start))
        let highlight = NSRange(location: (prefix as NSString).length + range.location - start, length: range.length)
        return Hit(snippet: prefix + body + suffix, highlight: highlight, titleHighlight: nil)
    }

    private static func fold(_ text: String) -> String {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
    }

    private static func words(in text: String) -> [(text: String, range: NSRange)] {
        guard let regex = try? NSRegularExpression(pattern: "[\\p{L}\\p{N}']+") else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { (ns.substring(with: $0.range), $0.range) }
    }

    /// Edit distance between two words, stopping early once it's over `limit`.
    private static func distance(_ a: String, _ b: String, limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > limit { return limit + 1 }
        var previous = Array(0...b.count)
        for i in 1...max(a.count, 1) where !a.isEmpty {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where !b.isEmpty {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            if current.min() ?? 0 > limit { return limit + 1 }
            previous = current
        }
        return previous[b.count]
    }
}

/// Undo and Redo in the note editor. The editor rewrites its text for lists, checkboxes and
/// pictures (which clears the system's own undo), so the note keeps its own history: a snapshot
/// of the title and text before each change, with quick typing grouped into one step.
struct NoteHistory {
    struct State: Equatable {
        var title: String
        var body: String
    }

    /// Changes this close together are one step (a burst of typing).
    static let groupingInterval: TimeInterval = 1
    static let limit = 100

    private(set) var undoStack: [State] = []
    private(set) var redoStack: [State] = []
    private var lastChange: Date = .distantPast

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// A change is about to replace `before`.
    mutating func record(_ before: State, at now: Date = Date()) {
        if undoStack.isEmpty || now.timeIntervalSince(lastChange) > Self.groupingInterval {
            undoStack.append(before)
            if undoStack.count > Self.limit { undoStack.removeFirst() }
        }
        lastChange = now
        redoStack.removeAll()
    }

    /// Steps back: returns the state to show (nil if there's nothing to undo).
    mutating func undo(from current: State) -> State? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        lastChange = .distantPast // the next change starts a new step
        return previous
    }

    mutating func redo(from current: State) -> State? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        lastChange = .distantPast
        return next
    }
}

/// Recently Deleted: deleted notes are kept for 30 days, then removed for good.
enum NotesTrash {
    static let keepDays = 30

    /// Removes notes deleted more than 30 days ago.
    static func purged(_ notes: [Note], now: Date = Date()) -> [Note] {
        notes.filter { note in
            guard let deletedAt = note.deletedAt else { return true }
            return now.timeIntervalSince(deletedAt) < TimeInterval(keepDays * 24 * 3600)
        }
    }

    /// Whole days left before a deleted note is removed ("27 days").
    static func daysLeft(_ note: Note, now: Date = Date()) -> Int {
        guard let deletedAt = note.deletedAt else { return keepDays }
        let left = TimeInterval(keepDays * 24 * 3600) - now.timeIntervalSince(deletedAt)
        return max(0, Int((left / (24 * 3600)).rounded(.up)))
    }
}

enum NoteStorage {
    private static let key = "notes.v1"

    static func load() -> [Note] {
        guard let data = AlarmStorage.defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Note].self, from: data)) ?? []
    }

    static func save(_ notes: [Note]) {
        guard let data = try? JSONEncoder().encode(notes) else { return }
        AlarmStorage.defaults.set(data, forKey: key)
    }
}

/// Lists inside a note, like Apple Notes: checklists, bulleted and numbered lists. A checklist
/// item is a line that starts with "☐ " (to do) or "☑ " (done), a bullet starts with "• " and a
/// numbered line with "1. ". All stay readable when copied. Positions
/// are UTF-16 offsets, as UITextView uses.
enum NoteChecklist {
    static let uncheckedPrefix = "☐ "
    static let checkedPrefix = "☑ "
    static let bulletPrefix = "• "
    /// Checkbox and bullet prefixes are two UTF-16 units long (numbers vary: see prefixLength(of:)).
    static let prefixLength = 2

    enum LineKind: Equatable { case plain, unchecked, checked, bullet, numbered }

    /// Which kind of list the list button makes.
    enum ListStyle: CaseIterable { case checklist, bullets, numbers }

    static func kind(of line: String) -> LineKind {
        if line.hasPrefix(uncheckedPrefix) { return .unchecked }
        if line.hasPrefix(checkedPrefix) { return .checked }
        if line.hasPrefix(bulletPrefix) { return .bullet }
        if numberPrefixLength(line) != nil { return .numbered }
        return .plain
    }

    /// The length of the line's list marker ("☐ ", "• ", "12. "), 0 for plain text.
    static func prefixLength(of line: String) -> Int {
        switch kind(of: line) {
        case .plain: 0
        case .numbered: numberPrefixLength(line) ?? 0
        case .unchecked, .checked, .bullet: prefixLength
        }
    }

    /// "12. milk" → 4: one to three digits, a dot and a space.
    private static func numberPrefixLength(_ line: String) -> Int? {
        let units = Array(line.utf16.prefix(5))
        var digits = 0
        while digits < units.count, digits < 3, (48...57).contains(units[digits]) { digits += 1 }
        guard digits > 0, units.count >= digits + 2, units[digits] == 46, units[digits + 1] == 32 else { return nil }
        return digits + 2
    }

    /// The number of a numbered line ("3. eggs" → 3).
    private static func number(of line: String) -> Int? {
        guard let length = numberPrefixLength(line) else { return nil }
        return Int(line.prefix(length - 2))
    }

    private static func isItem(_ kind: LineKind) -> Bool { kind == .unchecked || kind == .checked }

    /// Where the cursor goes when you press Return in the title: the start of the first line's
    /// text (after its checkbox, bullet or number, if it has one).
    static func firstLineCaret(in text: String) -> Int {
        prefixLength(of: (text as NSString).substring(with: lineRange(in: text, at: 0)))
    }

    /// The line containing `location`, without its line break.
    static func lineRange(in text: String, at location: Int) -> NSRange {
        let ns = text as NSString
        let clamped = max(0, min(location, ns.length))
        var range = ns.lineRange(for: NSRange(location: clamped, length: 0))
        let line = ns.substring(with: range)
        if line.hasSuffix("\n") { range.length -= 1 }
        return range
    }

    /// Every line of the text with its kind and range, for styling.
    static func lines(in text: String) -> [(range: NSRange, kind: LineKind)] {
        let ns = text as NSString
        var result: [(NSRange, LineKind)] = []
        var location = 0
        repeat {
            let range = lineRange(in: text, at: location)
            result.append((range, kind(of: ns.substring(with: range))))
            location = range.location + range.length + 1
        } while location <= ns.length
        return result
    }

    /// Checks or unchecks the item on the line at `location`. Nil if that line isn't an item.
    static func toggleItem(in text: String, at location: Int) -> String? {
        let ns = text as NSString
        let range = lineRange(in: text, at: location)
        let prefixRange = NSRange(location: range.location, length: prefixLength)
        switch kind(of: ns.substring(with: range)) {
        case .unchecked: return ns.replacingCharacters(in: prefixRange, with: checkedPrefix)
        case .checked: return ns.replacingCharacters(in: prefixRange, with: uncheckedPrefix)
        case .plain, .bullet, .numbered: return nil
        }
    }

    /// The checklist option: turns the selected lines into items, or back into plain text when
    /// they all are items already. Returns the new text and where the cursor goes.
    static func toggleChecklist(in text: String, selection: NSRange) -> (text: String, selection: NSRange) {
        toggleList(.checklist, in: text, selection: selection)
    }

    /// The bulleted list option: turns the selected lines into bullets (•), or back into plain text.
    static func toggleBullets(in text: String, selection: NSRange) -> (text: String, selection: NSRange) {
        toggleList(.bullets, in: text, selection: selection)
    }

    /// Turns the selected lines into a list of `style`, or back into plain text when they all are
    /// that kind already. Other list kinds switch over. Numbers always count 1, 2, 3…
    static func toggleList(_ style: ListStyle, in text: String, selection: NSRange) -> (text: String, selection: NSRange) {
        let ns = text as NSString
        let first = lineRange(in: text, at: selection.location)
        let last = lineRange(in: text, at: selection.location + selection.length)
        let block = NSRange(location: first.location, length: last.location + last.length - first.location)
        let blockLines = ns.substring(with: block).components(separatedBy: "\n")
        let matches: (LineKind) -> Bool = { kind in
            switch style {
            case .checklist: isItem(kind)
            case .bullets: kind == .bullet
            case .numbers: kind == .numbered
            }
        }
        let allAlready = blockLines.allSatisfy { matches(kind(of: $0)) }

        var delta = 0
        var counter = 0
        let changed = blockLines.map { line -> String in
            let lineKind = kind(of: line)
            let oldLength = prefixLength(of: line)
            if allAlready {
                delta -= oldLength
                return String(line.dropFirst(oldLength))
            }
            counter += 1
            if matches(lineKind) { return line }
            let prefix = switch style {
            case .checklist: uncheckedPrefix
            case .bullets: bulletPrefix
            case .numbers: "\(counter). "
            }
            // Another kind of list switches over: swap the marker.
            delta += (prefix as NSString).length - oldLength
            return prefix + line.dropFirst(oldLength)
        }
        let newText = ns.replacingCharacters(in: block, with: changed.joined(separator: "\n"))
        let caret = max(block.location, selection.location + selection.length + delta)
        let result = renumbered(newText, caret: min(caret, (newText as NSString).length))
        return (result.text, NSRange(location: result.caret, length: 0))
    }

    /// Numbers every run of numbered lines 1, 2, 3… (a line that isn't numbered ends a run),
    /// keeping the cursor on the same text.
    static func renumbered(_ text: String, caret: Int) -> (text: String, caret: Int) {
        var lines = text.components(separatedBy: "\n")
        var count = 0
        var position = 0
        var newCaret = caret
        for index in lines.indices {
            let line = lines[index]
            let lineLength = (line as NSString).length
            if let length = numberPrefixLength(line) {
                count += 1
                let prefix = "\(count). "
                if !line.hasPrefix(prefix) {
                    lines[index] = prefix + line.dropFirst(length)
                    if caret >= position + length { newCaret += (prefix as NSString).length - length }
                }
            } else {
                count = 0
            }
            position += lineLength + 1
        }
        return (lines.joined(separator: "\n"), newCaret)
    }

    /// Return on a list line starts the next one (the next number for numbered lists); Return on
    /// an empty one ends the list. Nil when the line isn't part of a list (a normal line break).
    static func handleReturn(in text: String, at location: Int) -> (text: String, caret: Int)? {
        let ns = text as NSString
        let range = lineRange(in: text, at: location)
        let line = ns.substring(with: range)
        let lineKind = kind(of: line)
        let length = prefixLength(of: line)
        guard lineKind != .plain, location >= range.location + length else { return nil }
        if line.dropFirst(length).trimmingCharacters(in: .whitespaces).isEmpty {
            let newText = ns.replacingCharacters(in: range, with: "")
            return renumbered(newText, caret: range.location)
        }
        let next: String = switch lineKind {
        case .bullet: bulletPrefix
        case .numbered: "\((number(of: line) ?? 0) + 1). "
        case .plain, .unchecked, .checked: uncheckedPrefix
        }
        let insert = "\n" + next
        let newText = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: insert)
        return renumbered(newText, caret: location + (insert as NSString).length)
    }

    /// Backspace on a list line's marker (its checkbox, bullet or number) removes the whole marker,
    /// leaving a plain line, instead of a character of it (a lone box would show as a square).
    /// Nil when the deletion isn't a single character inside a marker.
    static func backspace(in text: String, range: NSRange) -> (text: String, caret: Int)? {
        guard range.length == 1 else { return nil }
        let ns = text as NSString
        let line = lineRange(in: text, at: range.location)
        let length = prefixLength(of: ns.substring(with: line))
        guard length > 0, range.location >= line.location, NSMaxRange(range) <= line.location + length else { return nil }
        let newText = ns.replacingCharacters(in: NSRange(location: line.location, length: length), with: "")
        return renumbered(newText, caret: line.location)
    }

    /// Typing "- " or "* " at the start of a line makes a bullet, like Apple Notes. ("1. " is
    /// already a numbered line.)
    static func autoBullet(in text: String, at location: Int, typing: String) -> (text: String, caret: Int)? {
        guard typing == " " else { return nil }
        let ns = text as NSString
        let range = lineRange(in: text, at: location)
        let before = ns.substring(with: NSRange(location: range.location, length: location - range.location))
        guard before == "-" || before == "*" else { return nil }
        let newText = ns.replacingCharacters(in: NSRange(location: range.location, length: 1), with: bulletPrefix)
        return (newText, range.location + prefixLength)
    }

    /// Adds text to the end of a note. If the note ends with a list, each new line joins it
    /// ("add milk to my grocery list").
    static func appending(_ addition: String, to body: String) -> String {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return addition }
        let lastLine = trimmedBody.components(separatedBy: "\n").last ?? ""
        var lines = addition.components(separatedBy: "\n")
        let lastKind = kind(of: lastLine)
        if lastKind != .plain {
            lines = lines.map { line in
                let item = line.trimmingCharacters(in: .whitespaces)
                if item.isEmpty || kind(of: item) != .plain { return item }
                let text = item.replacingOccurrences(of: #"^[-*]\s*"#, with: "", options: .regularExpression)
                return switch lastKind {
                case .bullet: bulletPrefix + text
                case .numbered: "1. " + text // renumbered below
                case .plain, .unchecked, .checked: uncheckedPrefix + text
                }
            }
        }
        return renumbered(trimmedBody + "\n" + lines.joined(separator: "\n"), caret: 0).text
    }

    /// "2 of 5 done" for a note with a checklist.
    static func progress(of body: String) -> (done: Int, total: Int)? {
        let kinds = body.components(separatedBy: "\n").map(kind(of:)).filter(isItem)
        guard !kinds.isEmpty else { return nil }
        return (kinds.filter { $0 == .checked }.count, kinds.count)
    }
}
