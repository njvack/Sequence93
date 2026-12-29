import Combine
import SwiftUI

extension View {
    /// Undo and Redo buttons at the bottom, once there's something to undo.
    /// They're for every playlist: undoing shows the one that changes.
    func undoBar(for player: QueuePlayer, list: SongList) -> some View {
        modifier(UndoBar(playlists: player.playlists, list: list))
    }
}

private struct UndoBar: ViewModifier {
    let playlists: PlaylistStore
    let list: SongList

    /// Such as "Undo Remove Songs". Nil if there's nothing to undo.
    @State private var undoTitle: String?
    @State private var redoTitle: String?

    /// `UndoManager` isn't observable, but says when it has changed.
    private static let changes = NotificationCenter.default.publisher(for: .NSUndoManagerDidCloseUndoGroup)
        .merge(with: NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange))
        .merge(with: NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange))

    func body(content: Content) -> some View {
        content
            .onReceive(Self.changes) { _ in update() }
            // A change from another device clears the undo history, which it
            // doesn't say.
            .onChange(of: list.entries.map(\.id), initial: true) { update() }
            .toolbar {
                if undoTitle != nil || redoTitle != nil {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button(undoTitle ?? "Undo", systemImage: "arrow.uturn.backward") {
                            playlists.undoManager?.undo()
                        }
                        .disabled(undoTitle == nil)
                        Button(redoTitle ?? "Redo", systemImage: "arrow.uturn.forward") {
                            playlists.undoManager?.redo()
                        }
                        .disabled(redoTitle == nil)
                        Spacer()
                    }
                }
            }
    }

    private func update() {
        let manager = playlists.undoManager
        undoTitle = manager?.canUndo == true ? manager?.undoMenuItemTitle : nil
        redoTitle = manager?.canRedo == true ? manager?.redoMenuItemTitle : nil
    }
}
