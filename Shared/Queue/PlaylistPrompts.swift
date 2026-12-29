import Observation
import SwiftUI

/// Asks for a playlist's name, or whether to delete it. The menu bar and the
/// sidebar both ask through here, and the main window shows the question.
@Observable
final class PlaylistPrompts {
    enum Naming {
        case create([TrackerFile])
        case rename(SongList)
    }

    var isNaming = false
    var name = ""
    var isConfirmingDeletion = false
    private(set) var naming = Naming.create([])
    private(set) var listToDelete: SongList?

    /// Asks for the name of a new playlist of `files`.
    func create(with files: [TrackerFile] = [], suggestedName: String = "") {
        ask(.create(files), name: suggestedName)
    }

    /// Asks for the name of a new playlist with the same songs as `list`.
    func saveAs(_ list: SongList) {
        create(with: list.files, suggestedName: list.isQueue ? "" : String(localized: "\(list.title) copy"))
    }

    func rename(_ list: SongList) {
        ask(.rename(list), name: list.title)
    }

    func delete(_ list: SongList) {
        listToDelete = list
        isConfirmingDeletion = true
    }

    private func ask(_ naming: Naming, name: String) {
        self.naming = naming
        self.name = name
        isNaming = true
    }
}

extension View {
    /// Shows the player's playlist prompts over this view.
    func playlistPrompts(for player: QueuePlayer) -> some View {
        modifier(PlaylistPromptsModifier(player: player))
    }
}

private struct PlaylistPromptsModifier: ViewModifier {
    let player: QueuePlayer

    func body(content: Content) -> some View {
        @Bindable var prompts = player.playlistPrompts
        content
            .alert(namingTitle, isPresented: $prompts.isNaming) {
                TextField("Name", text: $prompts.name)
                Button(isCreating ? "Create" : "Rename") {
                    player.finishNaming()
                }
                .disabled(prompts.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Delete “\(prompts.listToDelete?.title ?? "")”?",
                isPresented: $prompts.isConfirmingDeletion
            ) {
                Button("Delete", role: .destructive) {
                    if let list = prompts.listToDelete {
                        player.playlists.delete(list)
                    }
                }
            } message: {
                Text("You can’t undo this. If you use a library folder, the playlist goes from your other devices too. The song files stay where they are.")
            }
    }

    private var isCreating: Bool {
        if case .create = player.playlistPrompts.naming {
            return true
        }
        return false
    }

    private var namingTitle: Text {
        isCreating ? Text("New Playlist") : Text("Rename Playlist")
    }
}
