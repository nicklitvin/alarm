import CryptoKit
import Observation
import SwiftUI
import UIKit

/// Share Link: encrypts a copy of a note (pictures included), saves it on the website and gives its
/// link. The copy doesn't change when the note does, and is deleted after 30 days. The server can't read it: see `NoteShareLink`.
@MainActor
enum NoteSharing {
    enum Failure: Error { case server, badLink }

    /// The website takes about 4.4 MB; pictures grow by a third as text.
    private static let picturesLimit = 3_000_000

    static func share(title: String, body: String) async throws -> URL {
        let shared = SharedNote(title: title, body: body, images: pictures(in: body))
        let key = SymmetricKey(size: .bits128)
        let sealed = try AES.GCM.seal(JSONEncoder().encode(shared), using: key)
        guard let data = sealed.combined else { throw Failure.server }

        var request = URLRequest(url: NoteShareLink.api)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (reply, response) = try await URLSession.shared.upload(for: request, from: data)
        guard (response as? HTTPURLResponse)?.statusCode == 201 else { throw Failure.server }
        let id = try JSONDecoder().decode([String: String].self, from: reply)["id"] ?? ""
        guard let link = NoteShareLink(id: id, key: NoteShareLink.hex(key.withUnsafeBytes { Data($0) })) else { throw Failure.server }
        return link.url
    }

    static func load(_ link: NoteShareLink) async throws -> SharedNote {
        let (data, response) = try await URLSession.shared.data(from: link.downloadURL)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 404: throw Failure.badLink
        default: throw Failure.server
        }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: SymmetricKey(data: link.keyData))
        return try JSONDecoder().decode(SharedNote.self, from: plain)
    }

    /// The note's pictures as they are, or made smaller if together they're too big to send.
    private static func pictures(in body: String) -> [String: Data] {
        let ids = NoteImageText.ids(in: body)
        let originals = ids.reduce(into: [UUID: Data]()) { $0[$1] = NoteImageStore.data($1) }
        let fits = originals.values.reduce(0) { $0 + $1.count } <= picturesLimit
        return originals.reduce(into: [String: Data]()) { result, picture in
            result[picture.key.uuidString] = fits ? picture.value
                : NoteImageStore.smallerData(picture.key, limit: picturesLimit / originals.count)
        }
    }
}

/// Opens share links: downloads the note and adds a copy of it to Notes.
@MainActor
@Observable
final class SharedNoteOpener {
    static let shared = SharedNoteOpener()

    private(set) var isLoading = false
    /// Why the last link didn't open (shown as an alert).
    var problem: String?

    func open(_ url: URL) {
        guard !isLoading else { return }
        guard let link = NoteShareLink(url: url) else {
            problem = "Check that you have the whole link."
            return
        }
        isLoading = true
        Task {
            defer { isLoading = false }
            do {
                let shared = try await NoteSharing.load(link)
                var saved: [UUID: UUID] = [:]
                for (name, data) in shared.images {
                    guard let id = UUID(uuidString: name), let image = UIImage(data: data) else { continue }
                    saved[id] = NoteImageStore.save(image)
                }
                let note = NotesController.shared.add(title: shared.title, body: shared.body(savedImages: saved))
                AppNavigation.shared.open(.note(note.id))
            } catch NoteSharing.Failure.badLink {
                problem = "Shared notes are deleted after 30 days, so it may have expired. Otherwise, check that you have the whole link."
            } catch {
                problem = "Check your internet connection and that you have the whole link, then try again."
            }
        }
    }
}

/// While a shared note opens: a spinner, and an alert if it can't.
struct SharedNoteStatus: ViewModifier {
    @State private var opener = SharedNoteOpener.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                if opener.isLoading {
                    ProgressView("Opening note…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .alert("Couldn't Open the Shared Note", isPresented: Binding(
                get: { opener.problem != nil },
                set: { if !$0 { opener.problem = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(opener.problem ?? "")
            }
    }
}
