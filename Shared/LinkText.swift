import Foundation

/// Links in notes and to-dos. A link is saved in the text as "[link](https://…)"; the app shows it
/// as the word "link" in blue (the rest is hidden) and opens the address when you tap it. Pasted or
/// typed web addresses become links on their own; anything else can be made one by hand (select
/// it, then Make Link). Copying gives the address itself.
enum LinkText {
    /// The word a link shows as.
    static let label = "link"
    private static let opening = "[\(label)]("

    struct Link: Equatable {
        /// The whole "[link](…)".
        let range: NSRange
        /// The visible word "link" inside it.
        let labelRange: NSRange
        /// The address, as written.
        let address: String
    }

    static func token(for address: String) -> String { "\(opening)\(address))" }

    /// Every "[link](…)" in the text. The address runs to the ")" that balances its "(" (so
    /// addresses with brackets, like Wikipedia's, work), and has no spaces.
    static func links(in text: String) -> [Link] {
        guard text.contains(opening) else { return [] }
        let ns = text as NSString
        var result: [Link] = []
        var searchStart = 0
        while searchStart < ns.length {
            let found = ns.range(of: opening, range: NSRange(location: searchStart, length: ns.length - searchStart))
            guard found.location != NSNotFound else { break }
            var index = NSMaxRange(found)
            var depth = 0
            var end: Int?
            while index < ns.length {
                let char = ns.character(at: index)
                if char == 32 || char == 10 || char == 9 { break } // no spaces in an address
                if char == 40 { depth += 1 } // (
                if char == 41 { // )
                    if depth == 0 { end = index; break }
                    depth -= 1
                }
                index += 1
            }
            if let end, end > NSMaxRange(found) {
                let address = ns.substring(with: NSRange(location: NSMaxRange(found), length: end - NSMaxRange(found)))
                result.append(Link(range: NSRange(location: found.location, length: end + 1 - found.location),
                                   labelRange: NSRange(location: found.location + 1, length: (label as NSString).length),
                                   address: address))
                searchStart = end + 1
            } else {
                searchStart = NSMaxRange(found)
            }
        }
        return result
    }

    /// The text as it reads on screen: each link is just "link".
    static func display(_ text: String) -> String { rewrite(text) { _ in label } }

    /// The text with each link written out as its address (for copying).
    static func expanded(_ text: String) -> String { rewrite(text) { $0.address } }

    private static func rewrite(_ text: String, _ transform: (Link) -> String) -> String {
        let found = links(in: text)
        guard !found.isEmpty else { return text }
        let result = NSMutableString(string: text)
        for link in found.reversed() { result.replaceCharacters(in: link.range, with: transform(link)) }
        return result as String
    }

    /// The address to open: "example.com" gets https://, an email address mailto:.
    static func url(for address: String) -> URL? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let colon = trimmed.firstIndex(of: ":"), trimmed[..<colon].allSatisfy({ $0.isLetter || $0 == "+" || $0 == "-" || $0 == "." }),
           !trimmed[..<colon].isEmpty, trimmed[trimmed.index(after: colon)...].first.map({ !$0.isNumber }) ?? false,
           let url = URL(string: trimmed) {
            return url // has a scheme (https:, mailto:, tel:, …)
        }
        if trimmed.contains("@"), !trimmed.contains("/") { return URL(string: "mailto:" + trimmed) }
        return URL(string: "https://" + trimmed)
    }

    // MARK: Spotting web addresses

    private static let tlds = "com|org|net|io|dev|app|co|edu|gov|me|ai|ly|gg|tv|uk|ca|de|fr|ru|us|info|xyz|so|to|fm|it|nl|es|jp|au|in|be|ch|se|pl|br|link|page|site|blog|news|shop"
    private static let detector: NSRegularExpression = {
        let tail = #"[^\s<>\[\]"'`]*"#
        let pattern = #"(?i)(?<![\w@.\-/])(?:(?:https?://|www\.)[^\s<>\[\]"'`]+|[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)*\.(?:"#
            + tlds + #")(?![\w\-@])(?:[/?#:]"# + tail + ")?)"
        return try! NSRegularExpression(pattern: pattern)
    }()

    /// Web addresses written out in the text (not already links), without trailing punctuation.
    static func addresses(in text: String) -> [NSRange] {
        let ns = text as NSString
        let existing = links(in: text).map(\.range)
        return detector.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            var range = match.range
            // A sentence's full stop or comma, or an unbalanced ")", isn't part of the address.
            while range.length > 0 {
                let last = ns.character(at: NSMaxRange(range) - 1)
                let sub = ns.substring(with: range)
                let unbalanced = last == 41 && sub.filter({ $0 == "(" }).count < sub.filter({ $0 == ")" }).count
                guard ".,;:!?".utf16.contains(last) || unbalanced else { break }
                range.length -= 1
            }
            guard range.length > 3, !existing.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return nil }
            // "http://" alone, or a "www." with nothing after it, isn't an address.
            let sub = ns.substring(with: range).lowercased()
            if sub.hasSuffix("://") || sub == "www." { return nil }
            return range
        }
    }

    /// Every web address in the text turned into a link (a pasted text, a to-do being saved).
    /// `alsoLinking`: other addresses that should become links too (ones made by hand before).
    static func linkify(_ text: String, alsoLinking extra: Set<String> = []) -> String {
        var ranges = addresses(in: text)
        if !extra.isEmpty {
            let ns = text as NSString
            let taken = links(in: text).map(\.range)
            for address in extra where !address.isEmpty {
                var start = 0
                while start < ns.length {
                    let found = ns.range(of: address, range: NSRange(location: start, length: ns.length - start))
                    guard found.location != NSNotFound else { break }
                    if !(ranges + taken).contains(where: { NSIntersectionRange($0, found).length > 0 }) { ranges.append(found) }
                    start = NSMaxRange(found)
                }
            }
        }
        guard !ranges.isEmpty else { return text }
        let result = NSMutableString(string: text)
        for range in ranges.sorted(by: { $0.location > $1.location }) {
            result.replaceCharacters(in: range, with: token(for: (text as NSString).substring(with: range)))
        }
        return result as String
    }

    /// Typing a space or Return right after a web address makes it a link: the address that ends
    /// exactly at `offset`, turned into a link, and how much longer the text got.
    static func linkifyAddress(endingAt offset: Int, in text: String) -> (text: String, growth: Int)? {
        guard let range = addresses(in: text).first(where: { NSMaxRange($0) == offset }) else { return nil }
        let link = token(for: (text as NSString).substring(with: range))
        let newText = (text as NSString).replacingCharacters(in: range, with: link)
        return (newText, (link as NSString).length - range.length)
    }

    /// Make Link: the selected text becomes a link to itself (spaces trimmed; inner spaces are
    /// written as %20). Nil if there's nothing to link or it already has a link in it.
    static func makeLink(in text: String, range: NSRange) -> (text: String, caret: Int)? {
        let ns = text as NSString
        guard range.length > 0, NSMaxRange(range) <= ns.length,
              !links(in: text).contains(where: { NSIntersectionRange($0.range, range).length > 0 }) else { return nil }
        let selected = ns.substring(with: range)
        let address = selected.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: "%20")
        guard !address.isEmpty else { return nil }
        // Keep the spaces around the selection where they were.
        let leading = selected.prefix { $0.isWhitespace || $0.isNewline }
        let trailing = String(selected.reversed().prefix { $0.isWhitespace || $0.isNewline }.reversed())
        let replacement = String(leading) + token(for: address) + trailing
        let newText = ns.replacingCharacters(in: range, with: replacement)
        let caret = range.location + (String(leading) + token(for: address) as NSString).length
        return (newText, caret)
    }

    /// Remove Link: the link goes back to being its address, as plain text.
    static func removeLink(_ link: Link, in text: String) -> (text: String, caret: Int) {
        let newText = (text as NSString).replacingCharacters(in: link.range, with: link.address)
        return (newText, link.range.location + (link.address as NSString).length)
    }

    // MARK: Editing around links

    /// The link the selection is in or touches, for the menu (Open Link, Remove Link).
    static func link(at range: NSRange, in text: String) -> Link? {
        links(in: text).first { link in
            range.length == 0
                ? range.location >= link.range.location && range.location <= NSMaxRange(link.range)
                : NSIntersectionRange(link.range, range).length > 0
        }
    }

    /// A link is one piece: the cursor never stops inside it. Where the cursor should go instead,
    /// if it's inside one: the end it was heading for (from `previous`), or the nearer end.
    static func caret(_ location: Int, previous: Int?, in text: String) -> Int? {
        guard let link = links(in: text).first(where: { location > $0.range.location && location < NSMaxRange($0.range) })
        else { return nil }
        let start = link.range.location, end = NSMaxRange(link.range)
        if let previous {
            if previous <= start { return end }
            if previous >= end { return start }
        }
        return location - start <= end - location ? start : end
    }

    /// An edit that cuts into a link takes the whole link (Backspace after a link deletes it in
    /// one go). Nil when the edit doesn't cut into one.
    static func expandedEdit(_ range: NSRange, in text: String) -> NSRange? {
        guard range.length > 0 else { return nil }
        var result = range
        for link in links(in: text)
        where NSIntersectionRange(link.range, range).length > 0 && NSUnionRange(link.range, range) != range {
            result = NSUnionRange(result, link.range)
        }
        return result == range ? nil : result
    }

    /// Edits that links take care of themselves: one that cuts into a link takes the whole link,
    /// typing inside one goes after it, and a pasted web address becomes a link. The new text and
    /// cursor, or nil to let the edit happen as usual.
    static func edit(in text: String, range: NSRange, replacement: String) -> (text: String, caret: Int)? {
        var target = expandedEdit(range, in: text) ?? range
        if range.length == 0, let inside = links(in: text).first(where: { range.location > $0.range.location && range.location < NSMaxRange($0.range) }) {
            target = NSRange(location: NSMaxRange(inside.range), length: 0)
        }
        let insert = (replacement as NSString).length > 1 ? linkify(replacement) : replacement
        guard target != range || insert != replacement else { return nil }
        let newText = (text as NSString).replacingCharacters(in: target, with: insert)
        return (newText, target.location + (insert as NSString).length)
    }
}
