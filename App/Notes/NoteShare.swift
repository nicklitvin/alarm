import Foundation

/// A note's share link: https://…/n/<id>#<key>. The website keeps an encrypted copy under the ID;
/// the key is only in the link (the part after "#" is never sent to a server), so nobody without
/// the link can read the note. With the app installed the link opens here (a universal link, see
/// web/public/.well-known); otherwise the website shows the note.
struct NoteShareLink: Equatable {
    static let host = "alarm-five-theta.vercel.app"
    /// The website's "Open in the app" button uses alarmapp://shared-note/<id>#<key>.
    static let appHost = "shared-note"
    static let api = URL(string: "https://\(host)/api/notes")!

    /// Shown before a link is made. The website deletes the copy by itself (KEEP_DAYS in web/api/_expiry.ts).
    static let explanation = """
        A copy of this note, pictures included, is encrypted and saved online. Anyone with the link can read it and add it to their own notes.

        Changes you make later aren't added. After 30 days the copy is deleted and the link stops working.
        """

    /// Both are 32 lowercase hex digits.
    let id: String
    let key: String

    init?(id: String, key: String) {
        let id = id.lowercased(), key = key.lowercased()
        guard Self.isHex(id), Self.isHex(key) else { return nil }
        self.id = id
        self.key = key
    }

    init?(url: URL) {
        guard Self.isShareLink(url), let id = url.pathComponents.last, let key = url.fragment else { return nil }
        self.init(id: id, key: key)
    }

    /// Whether this is meant to be a shared note (it may still be cut short: then `init` fails).
    static func isShareLink(_ url: URL) -> Bool {
        let parts = url.pathComponents.filter { $0 != "/" }
        switch url.scheme?.lowercased() {
        case "https": return url.host?.lowercased() == host && parts.count == 2 && parts[0] == "n"
        case DeepLink.scheme: return url.host?.lowercased() == appHost
        default: return false
        }
    }

    var url: URL { URL(string: "https://\(Self.host)/n/\(id)#\(key)")! }

    /// Where the encrypted note is.
    var downloadURL: URL { URL(string: "\(Self.api.absoluteString)?id=\(id)")! }

    var keyData: Data {
        let digits = Array(key)
        return Data(stride(from: 0, to: digits.count, by: 2).compactMap { UInt8(String(digits[$0...$0 + 1]), radix: 16) })
    }

    static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    private static func isHex(_ text: String) -> Bool {
        text.utf8.count == 32 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

/// What a share link holds (before encryption): the note and its pictures. The website reads the
/// same JSON (web/src/logic/share.ts).
struct SharedNote: Codable, Equatable {
    var version = 1
    var title: String
    var body: String
    /// JPEGs, by the ID on their "[image:<id>]" line.
    var images: [String: Data]

    /// The body for a new copy of the note: each picture gets the ID it was saved under here, and
    /// pictures that didn't come along are left out.
    func body(savedImages: [UUID: UUID]) -> String {
        body.components(separatedBy: "\n").compactMap { line in
            guard let id = NoteImageText.imageID(inLine: line) else { return line }
            return savedImages[id].map(NoteImageText.token)
        }
        .joined(separator: "\n")
    }
}
