import SwiftUI

/// Notes you deleted, kept for 30 days: recover them or delete them for good.
/// Opened from Notes settings.
struct RecentlyDeletedView: View {
    @State private var controller = NotesController.shared
    @State private var chosen: Note?
    @State private var confirmDeleteAll = false

    var body: some View {
        Group {
            if controller.deletedNotes.isEmpty {
                // Nothing else on screen when it's empty.
                ContentUnavailableView("No Recently Deleted Notes", systemImage: "trash",
                                       description: Text("Notes you delete stay here for \(NotesTrash.keepDays) days."))
            } else {
                List {
                    Section {
                        ForEach(controller.deletedNotes) { note in
                            Button { Analytics.tap(.deletedOpenNote); chosen = note } label: { row(note) }
                                .foregroundStyle(.primary)
                                .swipeActions(edge: .leading) {
                                    Button("Recover", systemImage: "arrow.uturn.backward") { recover(note) }
                                        .tint(.orange)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button("Delete", systemImage: "trash", role: .destructive) { Analytics.tap(.deletedDelete); controller.deletePermanently(note.id) }
                                        .tint(.red)
                                }
                        }
                    } footer: {
                        Text("Notes are removed for good \(NotesTrash.keepDays) days after you delete them. Tap one to recover it.")
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
            .navigationTitle("Recently Deleted")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if !controller.deletedNotes.isEmpty {
                    HStack(spacing: 10) {
                        Button { Analytics.tap(.deletedRecoverAll); withAnimation { controller.recoverAll() } } label: {
                            Text("Recover All").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        Button(role: .destructive) { Analytics.tap(.deletedDeleteAll); confirmDeleteAll = true } label: {
                            Text("Delete All").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                    }
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .frame(maxWidth: 400)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .alert(chosen.map { "Recover “\($0.displayTitle)”?" } ?? "", isPresented: Binding(
                get: { chosen != nil }, set: { if !$0 { chosen = nil } }
            ), presenting: chosen) { note in
                Button("Recover") { recover(note) }
                Button("Delete Permanently", role: .destructive) { Analytics.tap(.deletedDelete); controller.deletePermanently(note.id) }
                Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
            } message: { note in
                Text("It goes back to your notes. Otherwise it's removed in \(NotesTrash.daysLeft(note)) day\(NotesTrash.daysLeft(note) == 1 ? "" : "s").")
            }
            .alert("Delete all recently deleted notes?", isPresented: $confirmDeleteAll) {
                Button("Delete All", role: .destructive) {
                    Analytics.tap(.deletedConfirmDeleteAll)
                    withAnimation { controller.emptyRecentlyDeleted() }
                }
                Button("Cancel", role: .cancel) { Analytics.tap(.alertCancel) }
            } message: {
                Text("This can't be undone.")
            }
            .tint(.orange)
    }

    private func row(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(note.displayTitle)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 6) {
                let days = NotesTrash.daysLeft(note)
                Text("\(days) day\(days == 1 ? "" : "s") left")
                    .foregroundStyle(.secondary)
                if !note.preview.isEmpty {
                    Text(note.preview)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func recover(_ note: Note) {
        Analytics.tap(.deletedRecover)
        withAnimation { controller.recover(note.id) }
    }
}
