import SwiftUI

/// The queue and the named playlists. Tapping one shows its songs.
struct PlaylistsScreen: View {
    let player: QueuePlayer

    /// Nil when the list of playlists is what's on screen.
    @State private var selection: SongList.ID?
    @State private var isShowingSettings = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let playlists = player.playlists
        List(selection: $selection) {
            PlaylistRow(player: player, list: playlists.queue)
                .tag(playlists.queue.id)
            Section("Playlists") {
                ForEach(playlists.playlists) { list in
                    PlaylistRow(player: player, list: list)
                        .tag(list.id)
                }
            }
        }
        .navigationTitle("Sequence93")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Playlist", systemImage: "plus") { player.playlistPrompts.create() }
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsScreen(player: player)
        }
        .onAppear {
            // Side by side, the shown playlist's songs are already on screen.
            if horizontalSizeClass == .regular {
                selection = playlists.shown.id
            }
        }
        .onChange(of: selection) {
            if let list = playlists.list(withID: selection), list !== playlists.shown {
                playlists.shown = list
            }
        }
        .onChange(of: playlists.shown.id) { selection = playlists.shown.id }
    }
}

private struct PlaylistRow: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        Label(list.title, systemImage: symbol)
            .badge(list.entries.count)
            .accessibilityValue(isPlaying ? Text("Playing") : Text(""))
            .contextMenu {
                Button("Play", systemImage: "play") { player.play(list) }
                    .disabled(list.entries.isEmpty)
                PlaylistActions(player: player, list: list)
            }
    }

    private var isPlaying: Bool {
        player.session.isPlaying && player.order.list === list
    }

    private var symbol: String {
        if isPlaying {
            return "speaker.wave.2.fill"
        }
        return list.isQueue ? "list.number" : "music.note.list"
    }
}

/// Menu items that change a whole playlist.
struct PlaylistActions: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        if list.isEdited {
            Button("Save Changes", systemImage: "square.and.arrow.down", action: list.save)
            Button("Revert to Saved", systemImage: "arrow.uturn.backward", action: list.revertToSaved)
        }
        Button(list.isQueue ? "Save as Playlist…" : "Duplicate…", systemImage: "plus.square.on.square") {
            player.playlistPrompts.saveAs(list)
        }
        .disabled(list.entries.isEmpty)
        if !list.isQueue {
            Button("Rename…", systemImage: "pencil") { player.playlistPrompts.rename(list) }
            Button("Delete…", systemImage: "trash", role: .destructive) { player.playlistPrompts.delete(list) }
        }
    }
}
