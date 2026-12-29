import SwiftUI

/// The queue and the named playlists. Click shows one's songs, double-click or
/// Return plays it, and files dropped from Finder are added to it.
struct PlaylistsView: View {
    let player: QueuePlayer

    var body: some View {
        let playlists = player.playlists
        List(selection: shownID) {
            PlaylistRow(player: player, list: playlists.queue)
                .tag(playlists.queue.id)
            Section("Playlists") {
                ForEach(playlists.playlists) { list in
                    PlaylistRow(player: player, list: list)
                        .tag(list.id)
                }
            }
        }
        .contextMenu(forSelectionType: SongList.ID.self) { ids in
            if let list = playlists.list(withID: ids.first) {
                PlaylistContextMenu(player: player, list: list)
            } else {
                Button("New Playlist…", systemImage: "plus") { player.playlistPrompts.create() }
            }
        } primaryAction: { ids in
            if let list = playlists.list(withID: ids.first) {
                player.play(list)
            }
        }
        .onDeleteCommand {
            if !playlists.shown.isQueue {
                player.playlistPrompts.delete(playlists.shown)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("New Playlist…", systemImage: "plus") { player.playlistPrompts.create() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Make a new playlist")
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    /// One list is always shown, so clicking empty space changes nothing.
    private var shownID: Binding<SongList.ID?> {
        Binding(
            get: { player.playlists.shown.id },
            set: { id in
                if let list = player.playlists.list(withID: id) {
                    player.playlists.shown = list
                }
            }
        )
    }
}

private struct PlaylistRow: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        HStack {
            Label(list.title, systemImage: symbol)
                .lineLimit(1)
            Spacer()
            if list.isEdited {
                Text("Edited")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Changes are kept, but not saved to the playlist yet")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isPlaying ? Text("Playing") : Text(""))
        .dropDestination(for: URL.self) { urls, _ in
            Task { await player.add(urls, to: list) }
            return !urls.isEmpty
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

private struct PlaylistContextMenu: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        Button("Play", systemImage: "play") { player.play(list) }
            .disabled(list.entries.isEmpty)
        Divider()
        if !list.isQueue {
            Button("Save", systemImage: "square.and.arrow.down", action: list.save)
                .disabled(!list.isEdited)
        }
        Button(list.isQueue ? "Save as Playlist…" : "Save As…", systemImage: "plus.square.on.square") {
            player.playlistPrompts.saveAs(list)
        }
        .disabled(list.entries.isEmpty)
        if !list.isQueue {
            Button("Revert to Saved", systemImage: "arrow.uturn.backward", action: list.revertToSaved)
                .disabled(!list.isEdited)
        }
        Button("Export…", systemImage: "square.and.arrow.up") { player.export(list) }
            .disabled(list.entries.isEmpty)
        if !list.isQueue {
            Divider()
            Button("Rename…", systemImage: "pencil") { player.playlistPrompts.rename(list) }
            Button("Delete…", systemImage: "trash") { player.playlistPrompts.delete(list) }
        }
    }
}

/// A submenu that adds `files` to another playlist, or to a new one.
struct AddToPlaylistMenu: View {
    let player: QueuePlayer
    let files: [TrackerFile]

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Menu("Add to Playlist", systemImage: "text.badge.plus") {
            Button("New Playlist…") {
                openWindow(id: Sequence93App.mainWindowID)
                player.playlistPrompts.create(with: files)
            }
            Divider()
            ForEach(player.playlists.all.filter { $0 !== player.playlists.shown }) { list in
                Button(list.title) { list.insert(files) }
            }
        }
    }
}
