import SwiftData
import SwiftUI

/// The play queue: double-click or Return plays, drag reorders, Delete
/// removes, and files dropped from Finder go in where they land.
struct QueueSidebar: View {
    let player: QueuePlayer

    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var queue = player.queue
        List(selection: $queue.selection) {
            ForEach(queue.entries) { entry in
                QueueRow(player: player, entry: entry)
            }
            .onMove(perform: queue.move)
            .dropDestination(for: URL.self) { urls, index in
                Task { await player.open(urls, at: index) }
            }
        }
        .contextMenu(forSelectionType: PlaylistEntry.ID.self) { ids in
            QueueContextMenu(player: player, ids: ids)
        } primaryAction: { ids in
            if let entry = queue.entries.first(where: { ids.contains($0.id) }) {
                player.play(entry)
            }
        }
        .onDeleteCommand { queue.remove(queue.selection) }
        .overlay {
            if queue.entries.isEmpty {
                ContentUnavailableView {
                    Label("Queue Is Empty", systemImage: "music.note.list")
                } description: {
                    Text("Drop modules or folders here.")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            QueueFooter(player: player)
        }
        .onChange(of: undoManager, initial: true) {
            queue.undoManager = undoManager
        }
    }
}

private struct QueueContextMenu: View {
    let player: QueuePlayer
    let ids: Set<PlaylistEntry.ID>

    var body: some View {
        if let entry = player.queue.entries.first(where: { ids.contains($0.id) }) {
            if ids.count == 1 {
                Button("Play", systemImage: "play") { player.play(entry) }
                if let file = entry.trackerFile {
                    Button("Show in Finder", systemImage: "folder") { player.showInFinder(file) }
                }
                Divider()
            }
            Button("Remove from Queue", systemImage: "minus.circle") { player.queue.remove(ids) }
        }
    }
}

private struct QueueFooter: View {
    let player: QueuePlayer

    var body: some View {
        HStack {
            Button("Add Files…", systemImage: "plus") {
                let urls = ModuleFile.chooseWithOpenPanel()
                Task { await player.open(urls) }
            }
            .labelStyle(.iconOnly)
            .help("Add files to the queue")
            Spacer()
            if player.isAdding {
                ProgressView()
                    .controlSize(.small)
            } else {
                Text("^[\(player.queue.entries.count) song](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
