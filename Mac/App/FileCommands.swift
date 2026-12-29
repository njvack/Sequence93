import SwiftUI

/// The File menu's commands for songs and playlists, and the Help menu.
struct FileCommands: Commands {
    let player: QueuePlayer
    let recentFiles: RecentFiles

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            FileMenu(player: player, recentFiles: recentFiles)
        }
        CommandGroup(after: .saveItem) {
            SaveMenu(player: player)
        }
        CommandGroup(replacing: .help) {
            HelpMenu()
        }
    }
}

private struct FileMenu: View {
    let player: QueuePlayer
    let recentFiles: RecentFiles

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Playlist…") {
            // The window asks for the name.
            openWindow(id: Sequence93App.mainWindowID)
            player.playlistPrompts.create()
        }
        .keyboardShortcut("n")
        Button("Open…") {
            open(ModuleFile.chooseWithOpenPanel())
        }
        .keyboardShortcut("o")
        Menu("Open Recent") {
            ForEach(recentFiles.urls, id: \.self) { url in
                Button(url.lastPathComponent) { open([url]) }
            }
            Divider()
            Button("Clear Menu", action: recentFiles.clear)
                .disabled(recentFiles.urls.isEmpty)
        }
    }

    private func open(_ urls: [URL]) {
        guard !urls.isEmpty else {
            return
        }
        // The window may have been closed while music played.
        openWindow(id: Sequence93App.mainWindowID)
        Task { await player.open(urls) }
    }
}

/// Acts on the playlist that the sidebar shows.
private struct SaveMenu: View {
    let player: QueuePlayer

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let list = player.playlists.shown
        Divider()
        Button("Save Playlist", action: list.save)
            .keyboardShortcut("s")
            .disabled(!list.isEdited)
        Button(list.isQueue ? "Save Queue as Playlist…" : "Save Playlist As…") {
            openWindow(id: Sequence93App.mainWindowID)
            player.playlistPrompts.saveAs(list)
        }
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(list.entries.isEmpty)
        Button("Revert to Saved", action: list.revertToSaved)
            .disabled(!list.isEdited)
        Button("Export…") { player.export(list) }
            .disabled(list.entries.isEmpty)
    }
}

private struct HelpMenu: View {
    var body: some View {
        if let url = URL(string: "https://github.com/njvack/Sequence93") {
            Link("Sequence93 on GitHub", destination: url)
        }
    }
}
