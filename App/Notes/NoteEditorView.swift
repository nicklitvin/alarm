import SwiftUI
import UIKit

/// Full-screen note editor. Saves as you type; an empty note is discarded when you leave.
struct NoteEditorView: View {
    @Environment(NotesController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID

    @State private var title = ""
    @State private var text = ""
    @State private var loaded = false
    @State private var copied = false
    @State private var sharing = false
    @State private var shareFailed = false
    @State private var confirmShare = false
    @State private var confirmDelete = false
    @State private var confirmClear = false
    @State private var bodyEditing = false
    @State private var commands = NoteEditorCommands()
    @State private var dictation = VoiceDictation()
    @Environment(\.scenePhase) private var scenePhase
    /// Undo and Redo (the note's own history, see NoteHistory).
    @State private var history = NoteHistory()
    /// A state set by loading, Undo or Redo (not by typing): not recorded as a change.
    @State private var expected: NoteHistory.State?
    /// The note as it was when you opened it.
    @State private var opened: NoteHistory.State?
    @FocusState private var focus: Field?

    private enum Field { case title }

    private var isTyping: Bool { focus != nil || bodyEditing }

    private func makeList(_ style: NoteChecklist.ListStyle) {
        focus = nil
        commands.toggleList(style)
    }

    private func goToFirstLine() {
        focus = nil
        bodyEditing = true
        DispatchQueue.main.async { commands.editFirstLine() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Title", text: $title, axis: .vertical)
                .font(.title.weight(.bold))
                .focused($focus, equals: .title)
                .submitLabel(.next)
                // A multi-line field types a line break on Return: instead, keep the title on its
                // own and go to the first line of the note.
                .onChange(of: title) { old, text in
                    guard text.contains("\n") else { return }
                    let withoutBreaks = text.replacingOccurrences(of: "\n", with: "")
                    // Return adds one line break; pasted line breaks become spaces.
                    if withoutBreaks == old {
                        title = old
                        goToFirstLine()
                    } else {
                        title = text.replacingOccurrences(of: "\n", with: " ")
                    }
                }
                .onSubmit { goToFirstLine() }
                .padding(.horizontal, 20)

            // The body fills the rest of the screen (tap anywhere below the text to keep writing),
            // scrolls to follow the cursor, and draws checklist items as tappable boxes.
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Start writing…")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 20)
                        .allowsHitTesting(false)
                }
                NoteBodyEditor(text: $text, isEditing: $bodyEditing, commands: commands)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        // No side padding here: the body runs edge to edge so its scroll bar sits at the screen's
        // right edge; the text keeps its 20 pt margins inside it (textContainerInset).
        .padding(.top, 8)
        // Floating at the bottom: the microphone (voice input), and while writing in the note one
        // list button (numbered, bulleted or checklist) and a round checkmark that finishes.
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 12) {
                dictationButton

                if bodyEditing {
                Menu {
                    // Choosing the kind the lines already are turns them back into text.
                    Button("Numbered List", systemImage: "list.number") { Analytics.tap(.editorNumberedList); makeList(.numbers) }
                    Button("Bulleted List", systemImage: "list.bullet") { Analytics.tap(.editorBulletedList); makeList(.bullets) }
                    Button("Checklist", systemImage: "checklist") { Analytics.tap(.editorChecklist); makeList(.checklist) }
                    Divider()
                    // A gray box with a copy button (or type /section); choosing it inside one takes
                    // the box away.
                    Button("Section", systemImage: "doc.on.doc") {
                        Analytics.tap(.editorSection)
                        focus = nil
                        commands.toggleSection()
                    }
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.orange)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(.regularMaterial))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                }
                .menuOrder(.fixed)
                .accessibilityLabel("Lists")
                .transition(.scale.combined(with: .opacity))
                }

                if isTyping {
                    Button {
                        Analytics.tap(.editorDone)
                        dictation.stop()
                        focus = nil
                        bodyEditing = false
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Circle().fill(Color.orange.gradient))
                            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                    }
                    .accessibilityLabel("Done")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.trailing, 20)
            .padding(.bottom, 20)
        }
        .animation(.snappy, value: isTyping)
        .animation(.snappy, value: bodyEditing)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Undo and Redo, always there; everything else in one menu.
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { Analytics.tap(.editorUndo); undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .imageScale(.large) // the same size as the tabs' header buttons
                }
                .disabled(!history.canUndo)
                .accessibilityLabel("Undo")
                Button { Analytics.tap(.editorRedo); redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .imageScale(.large)
                }
                .disabled(!history.canRedo)
                .accessibilityLabel("Redo")
            }
            ToolbarItem(placement: .topBarTrailing) {
                // A menu like the list button's. Its confirmations (Clear, Delete) open once the
                // menu has closed, so they always show.
                Menu {
                    Button("Copy", systemImage: "doc.on.doc") { Analytics.tap(.editorCopy); copyAll() }
                        .disabled(title.isEmpty && text.isEmpty)
                    Button("Share Link", systemImage: "link") { Analytics.tap(.editorShareLink); confirmShare = true }
                        .disabled(sharing || (title.isEmpty && text.isEmpty))
                    Button("Cut", systemImage: "scissors") { Analytics.tap(.editorCut); cutBody() }
                        .disabled(text.isEmpty)
                    Button("Clear", systemImage: "eraser") { Analytics.tap(.editorClear); confirmClear = true }
                        .disabled(text.isEmpty)
                    Divider()
                    // Destructive: shown in red.
                    Button("Delete", systemImage: "trash", role: .destructive) { Analytics.tap(.editorDelete); confirmDelete = true }
                } label: {
                    if sharing {
                        ProgressView()
                    } else {
                        Image(systemName: copied ? "checkmark" : "ellipsis")
                            .imageScale(.large)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .menuOrder(.fixed)
                .sensoryFeedback(.success, trigger: copied) { _, now in now }
                .accessibilityLabel(sharing ? "Making Link" : copied ? "Copied" : "More")
            }
        }
        // Alerts to confirm Clear and Delete.
        .alert("Clear this note?", isPresented: $confirmClear) {
            Button("Clear", role: .destructive) { Analytics.tap(.editorConfirmClear); text = "" }
            Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
        } message: {
            Text("Everything you wrote is removed. The title stays. Undo brings it back.")
        }
        .alert("Delete this note?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                Analytics.tap(.editorConfirmDelete)
                controller.delete(noteID)
                dismiss()
            }
            Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
        } message: {
            Text("It stays in Recently Deleted (Notes settings) for 30 days.")
        }
        .alert("Share This Note With a Link?", isPresented: $confirmShare) {
            Button("Copy Link") { Analytics.tap(.editorConfirmShareLink); shareLink() }
            Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
        } message: {
            Text(NoteShareLink.explanation)
        }
        .alert("Couldn't Share This Note", isPresented: $shareFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection and try again.")
        }
        .onAppear(perform: load)
        .onAppear { ReviewPrompt.shared.noteOpened(noteID) }
        .onChange(of: NoteHistory.State(title: title, body: text)) { old, new in
            defer { save() }
            guard loaded else { return }
            if new == expected { expected = nil; return } // loaded, undone or redone: not a change
            history.record(old)
        }
        .onChange(of: dictation.isListening) { _, listening in
            if !listening { commands.endDictation() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { dictation.stop() }
        }
        .alert(dictation.problem == .notAllowed ? "Allow Voice Input" : "Voice Input Isn't Available",
               isPresented: Binding(get: { dictation.problem != nil }, set: { if !$0 { dictation.problem = nil } })) {
            if dictation.problem == .notAllowed {
                Button("Open Settings") {
                    Analytics.tap(.openSystemSettings)
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            Button("OK", role: .cancel) { Analytics.tap(.alertOK) }
        } message: {
            Text(dictation.problem == .notAllowed
                 ? "To type notes by voice, turn on Microphone and Speech Recognition for Skip Alarm in Settings."
                 : "Speech recognition isn't available right now. Check your internet connection and try again.")
        }
        .onDisappear {
            dictation.stop()
            ReviewPrompt.shared.noteClosed(noteID)
            if let note = controller.note(noteID), note.isEmpty {
                controller.delete(noteID)
            } else if controller.note(noteID) != nil, let opened, opened != NoteHistory.State(title: title, body: text) {
                ReviewPrompt.shared.happened(.note)
                self.opened = NoteHistory.State(title: title, body: text)
            }
        }
    }

    /// The microphone: tap to say what to write (it goes in at the cursor, or on a new line at the
    /// end), tap again to stop. Red and moving with your voice while it listens.
    private var dictationButton: some View {
        Button {
            Analytics.tap(dictation.isListening ? .editorVoiceStop : .editorVoiceStart)
            dictation.toggle(onBegin: { commands.beginDictation() }, onText: { commands.dictate($0) })
        } label: {
            ZStack {
                if dictation.isListening {
                    Circle()
                        .fill(Color.red.opacity(0.25))
                        .scaleEffect(1 + dictation.level * 0.45)
                        .animation(.easeOut(duration: 0.12), value: dictation.level)
                }
                Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(dictation.isListening ? .white : .orange)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(dictation.isListening ? AnyShapeStyle(Color.red.gradient) : AnyShapeStyle(.regularMaterial)))
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 50, height: 50)
        }
        .accessibilityLabel(dictation.isListening ? "Stop Voice Input" : "Voice Input")
    }

    private func load() {
        guard !loaded, let note = controller.note(noteID) else { return }
        expected = NoteHistory.State(title: note.title, body: note.body)
        opened = expected
        title = note.title
        text = note.body
        loaded = true
        if note.isEmpty { focus = .title }
    }

    private func undo() {
        guard let state = history.undo(from: NoteHistory.State(title: title, body: text)) else { return }
        apply(state)
    }

    private func redo() {
        guard let state = history.redo(from: NoteHistory.State(title: title, body: text)) else { return }
        apply(state)
    }

    private func apply(_ state: NoteHistory.State) {
        expected = state
        title = state.title
        text = state.body
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Cut: copies everything below the title, then empties it (the title stays; Undo brings the
    /// text back).
    private func cutBody() {
        UIPasteboard.general.string = Note(title: "", body: text).copyText
        text = ""
        flashCopied()
    }

    private func copyAll() {
        UIPasteboard.general.string = Note(title: title, body: text).copyText
        flashCopied()
    }

    /// Share Link: saves an encrypted copy online and copies its link (see `NoteSharing`).
    private func shareLink() {
        sharing = true
        Task {
            defer { sharing = false }
            do {
                UIPasteboard.general.string = try await NoteSharing.share(title: title, body: text).absoluteString
                flashCopied()
            } catch {
                print("Skip Alarm: couldn't share a note: \(error)")
                shareFailed = true
            }
        }
    }

    private func flashCopied() {
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func save() {
        guard loaded, var note = controller.note(noteID) else { return }
        note.title = title
        note.body = text
        controller.update(note)
    }
}
