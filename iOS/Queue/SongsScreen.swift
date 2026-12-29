import SwiftUI
import UniformTypeIdentifiers

/// The songs in one list. Tapping one plays it.
struct SongsScreen: View {
    let player: QueuePlayer
    let list: SongList

    @State private var isAddingFiles = false

    var body: some View {
        List {
            ForEach(list.entries) { entry in
                Button {
                    player.play(entry, in: list)
                } label: {
                    SongRow(player: player, entry: entry)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    SongActions(player: player, list: list, entry: entry)
                }
            }
            .onMove(perform: list.move)
            .onDelete { offsets in
                list.remove(Set(offsets.map { list.entries[$0].id }))
            }
        }
        .listStyle(.plain)
        .overlay {
            if list.entries.isEmpty {
                emptyView
            }
        }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .undoBar(for: player, list: list)
        .fileImporter(
            isPresented: $isAddingFiles,
            allowedContentTypes: ModuleFile.contentTypes + [.folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                Task { await player.add(urls, to: list) }
            }
        }
    }

    private var emptyView: some View {
        ContentUnavailableView {
            Label(list.isQueue ? "Queue Is Empty" : "No Songs", systemImage: "music.note.list")
        } description: {
            Text("Add MOD, S3M, XM or IT files, or choose your library folder in Settings.")
        } actions: {
            Button("Add Files…") { isAddingFiles = true }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if player.isAdding {
                ProgressView()
            } else {
                Button("Add Files", systemImage: "plus") { isAddingFiles = true }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            EditButton()
                .disabled(list.entries.isEmpty)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                PlaylistActions(player: player, list: list)
            }
        }
    }
}

private struct SongActions: View {
    let player: QueuePlayer
    let list: SongList
    let entry: SongEntry

    var body: some View {
        Button("Play", systemImage: "play") { player.play(entry, in: list) }
        if let file = entry.trackerFile {
            Menu("Add to Playlist", systemImage: "text.badge.plus") {
                Button("New Playlist…") { player.playlistPrompts.create(with: [file]) }
                Divider()
                ForEach(player.playlists.all.filter { $0 !== list }) { other in
                    Button(other.title) { other.insert([file]) }
                }
            }
        }
        Button(
            list.isQueue ? "Remove from Queue" : "Remove from Playlist",
            systemImage: "minus.circle",
            role: .destructive
        ) {
            list.remove([entry.id])
        }
    }
}
