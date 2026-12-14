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
    @State private var confirmDelete = false
    @State private var confirmClear = false
    @State private var showMore = false
    @State private var bodyEditing = false
    @State private var commands = NoteEditorCommands()
    /// Undo and Redo (the note's own history, see NoteHistory).
    @State private var history = NoteHistory()
    /// A state set by loading, Undo or Redo (not by typing): not recorded as a change.
    @State private var expected: NoteHistory.State?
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
        // Floating above the keyboard while writing in the note: one list button (numbered,
        // bulleted or checklist) and a round checkmark that finishes. Just opening a note shows
        // neither.
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 12) {
                if bodyEditing {
                Menu {
                    // Choosing the kind the lines already are turns them back into text.
                    Button("Numbered List", systemImage: "list.number") { makeList(.numbers) }
                    Button("Bulleted List", systemImage: "list.bullet") { makeList(.bullets) }
                    Button("Checklist", systemImage: "checklist") { makeList(.checklist) }
                    Divider()
                    // A gray box with a copy button (or type /section); choosing it inside one takes
                    // the box away.
                    Button("Section", systemImage: "doc.on.doc") {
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
                Button { undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .imageScale(.large) // the same size as the tabs' header buttons
                }
                .disabled(!history.canUndo)
                .accessibilityLabel("Undo")
                Button { redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .imageScale(.large)
                }
                .disabled(!history.canRedo)
                .accessibilityLabel("Redo")
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Our own small dropdown (not a system menu), so Delete is red on iPhone and Mac.
                Button { showMore = true } label: {
                    Image(systemName: copied ? "checkmark" : "ellipsis")
                        .imageScale(.large)
                        .contentTransition(.symbolEffect(.replace))
                }
                .sensoryFeedback(.success, trigger: copied) { _, now in now }
                .accessibilityLabel(copied ? "Copied" : "More")
                .popover(isPresented: $showMore, arrowEdge: .top) {
                    VStack(spacing: 0) {
                        moreRow("Copy", systemImage: "doc.on.doc", disabled: title.isEmpty && text.isEmpty) { copyAll() }
                        Divider()
                        moreRow("Cut", systemImage: "scissors", disabled: text.isEmpty) { cutBody() }
                        Divider()
                        moreRow("Clear", systemImage: "eraser", disabled: text.isEmpty) { confirmClear = true }
                        Divider()
                        moreRow("Delete", systemImage: "trash", tint: .red) { confirmDelete = true }
                    }
                    .frame(width: 230)
                    .presentationCompactAdaptation(.popover)
                }
            }
        }
        // Alerts (centered, no popover arrow) to confirm Clear and Delete.
        .alert("Clear this note?", isPresented: $confirmClear) {
            Button("Clear", role: .destructive) { text = "" }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everything you wrote is removed. The title stays. Undo brings it back.")
        }
        .alert("Delete this note?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                controller.delete(noteID)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It stays in Recently Deleted (Notes settings) for 30 days.")
        }
        .onAppear(perform: load)
        .onChange(of: NoteHistory.State(title: title, body: text)) { old, new in
            defer { save() }
            guard loaded else { return }
            if new == expected { expected = nil; return } // loaded, undone or redone: not a change
            history.record(old)
        }
        .onDisappear {
            if let note = controller.note(noteID), note.isEmpty { controller.delete(noteID) }
        }
    }

    private func load() {
        guard !loaded, let note = controller.note(noteID) else { return }
        expected = NoteHistory.State(title: note.title, body: note.body)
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

    /// A row of the ⋯ dropdown: the title on the left, its icon on the right, like a menu.
    private func moreRow(_ label: String, systemImage: String, tint: Color = .primary, disabled: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button {
            showMore = false
            action()
        } label: {
            HStack {
                Text(label)
                Spacer()
                Image(systemName: systemImage)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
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
