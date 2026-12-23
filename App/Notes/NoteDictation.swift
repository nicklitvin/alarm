import Foundation

/// Where spoken words go in a note, and the spacing around them. Dictation updates the same
/// stretch of text again and again as the words come in (each update replaces the last).
enum NoteDictation {
    /// Where to start: at the cursor while typing (replacing any selection), otherwise on a new line at
    /// the end of the note.
    static func anchor(in text: String, selection: NSRange?) -> (text: String, range: NSRange) {
        let ns = text as NSString
        if let selection, selection.location <= ns.length {
            let range = NSRange(location: selection.location, length: min(selection.length, ns.length - selection.location))
            return (ns.replacingCharacters(in: range, with: ""), NSRange(location: range.location, length: 0))
        }
        var base = text
        if !base.isEmpty, !base.hasSuffix("\n") { base += "\n" }
        return (base, NSRange(location: (base as NSString).length, length: 0))
    }

    /// `spoken` put in place of `range`, with a space before it if it follows a word and one after it
    /// if a word follows. Returns the new text and the range the spoken text now takes up (for the
    /// next update).
    static func insert(_ spoken: String, into text: String, replacing range: NSRange) -> (text: String, range: NSRange) {
        let ns = text as NSString
        let range = NSRange(location: min(range.location, ns.length),
                            length: max(0, min(range.length, ns.length - min(range.location, ns.length))))
        let words = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else {
            return (ns.replacingCharacters(in: range, with: ""), NSRange(location: range.location, length: 0))
        }
        let before = range.location > 0 ? ns.substring(with: NSRange(location: range.location - 1, length: 1)) : ""
        let afterIndex = range.location + range.length
        let after = afterIndex < ns.length ? ns.substring(with: NSRange(location: afterIndex, length: 1)) : ""

        var piece = words
        if let last = before.last, !last.isWhitespace, !"([{\"'".contains(last) { piece = " " + piece }
        if let next = after.first, !next.isWhitespace, !".,;:!?)]}".contains(next) { piece += " " }
        return (ns.replacingCharacters(in: range, with: piece),
                NSRange(location: range.location, length: (piece as NSString).length))
    }
}
