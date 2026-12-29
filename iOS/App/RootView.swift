import SwiftUI

/// The playlists and their songs, with the player at the bottom.
struct RootView: View {
    let player: QueuePlayer

    @State private var isShowingPlayer = false
    @Environment(\.undoManager) private var undoManager
    /// For when the window has none.
    @State private var ownUndoManager = UndoManager()

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                PlaylistsScreen(player: player)
            } detail: {
                SongsScreen(player: player, list: player.playlists.shown)
                    .id(player.playlists.shown.id)
            }
            if player.session.info != nil {
                MiniPlayer(player: player) { isShowingPlayer = true }
            }
        }
        .fullScreenCover(isPresented: $isShowingPlayer) {
            PlayerScreen(player: player)
        }
        .errorAlert(for: player, isActive: !isShowingPlayer)
        .playlistPrompts(for: player)
        .libraryFolderPrompt(for: player)
        .onChange(of: undoManager, initial: true) {
            player.playlists.undoManager = undoManager ?? ownUndoManager
        }
        .task(id: player.session.isPlaying) { await followPlayback() }
        // The palette in Design/ is dark only.
        .preferredColorScheme(.dark)
    }

    /// Keeps the time up to date when there's no pattern view to do it.
    private func followPlayback() async {
        while player.session.isPlaying, !Task.isCancelled {
            player.session.updatePlaybackState()
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}
