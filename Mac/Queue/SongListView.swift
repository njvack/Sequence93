import SwiftUI

/// The songs in one list, and the editor for them: double-click or Return
/// plays, drag reorders, Delete removes, and files dropped from Finder go in
/// where they land.
struct SongListView: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        @Bindable var list = list
        List(selection: $list.selection) {
            ForEach(list.entries) { entry in
                SongRow(player: player, entry: entry)
            }
            .onMove(perform: list.move)
            .dropDestination(for: URL.self) { urls, index in
                Task { await player.add(urls, to: list, at: index) }
            }
        }
        .contextMenu(forSelectionType: SongEntry.ID.self) { ids in
            SongContextMenu(player: player, list: list, ids: ids)
        } primaryAction: { ids in
            if let entry = list.entries.first(where: { ids.contains($0.id) }) {
                player.play(entry, in: list)
            }
        }
        .onDeleteCommand { list.remove(list.selection) }
        // An empty List has no rows to drop between, so take drops here too.
        // Otherwise they'd go to the window, which adds them to the queue.
        .dropDestination(for: URL.self) { urls, _ in
            Task { await player.add(urls, to: list) }
            return !urls.isEmpty
        }
        .overlay {
            if list.entries.isEmpty {
                ContentUnavailableView {
                    Label(list.isQueue ? "Queue Is Empty" : "No Songs", systemImage: "music.note.list")
                } description: {
                    Text("Drop modules or folders here.")
                }
                .allowsHitTesting(false)
            }
        }
        .safeAreaInset(edge: .bottom) {
            SongListFooter(player: player, list: list)
        }
    }
}

private struct SongContextMenu: View {
    let player: QueuePlayer
    let list: SongList
    let ids: Set<SongEntry.ID>

    var body: some View {
        let entries = list.entries.filter { ids.contains($0.id) }
        if let entry = entries.first {
            if entries.count == 1 {
                Button("Play", systemImage: "play") { player.play(entry, in: list) }
                if let file = entry.trackerFile {
                    Button("Show in Finder", systemImage: "folder") { player.showInFinder(file) }
                }
                Divider()
            }
            AddToPlaylistMenu(player: player, files: entries.compactMap(\.trackerFile))
            Button(
                list.isQueue ? "Remove from Queue" : "Remove from Playlist",
                systemImage: "minus.circle"
            ) {
                list.remove(ids)
            }
        }
    }
}

private struct SongListFooter: View {
    let player: QueuePlayer
    let list: SongList

    var body: some View {
        HStack {
            Button("Add Files…", systemImage: "plus") {
                let urls = ModuleFile.chooseWithOpenPanel()
                Task { await player.add(urls, to: list) }
            }
            .labelStyle(.iconOnly)
            .help(list.isQueue ? Text("Add files to the queue") : Text("Add files to this playlist"))
            Spacer()
            if player.isAdding {
                ProgressView()
                    .controlSize(.small)
            } else {
                Text("^[\(list.entries.count) song](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
