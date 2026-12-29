import SwiftUI

/// The playlists, and below them the songs in the selected one.
struct Sidebar: View {
    let player: QueuePlayer

    @Environment(\.undoManager) private var undoManager

    var body: some View {
        VSplitView {
            PlaylistsView(player: player)
                .frame(minHeight: 90, idealHeight: 150)
            SongListView(player: player, list: player.playlists.shown)
                // Each list keeps its own scroll position and drag state.
                .id(player.playlists.shown.id)
                .frame(minHeight: 150, maxHeight: .infinity)
        }
        .onChange(of: undoManager, initial: true) {
            player.playlists.undoManager = undoManager
        }
    }
}
