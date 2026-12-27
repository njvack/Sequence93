import SwiftUI

/// File > Open and Open Recent, and the Help menu.
struct FileCommands: Commands {
    let player: QueuePlayer

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            FileMenu(player: player)
        }
        CommandGroup(replacing: .help) {
            HelpMenu()
        }
    }
}

private struct FileMenu: View {
    let player: QueuePlayer

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open…") {
            open(ModuleFile.chooseWithOpenPanel())
        }
        .keyboardShortcut("o")
        Menu("Open Recent") {
            ForEach(player.recentURLs, id: \.self) { url in
                Button(url.lastPathComponent) { open([url]) }
            }
            Divider()
            Button("Clear Menu", action: player.clearRecentURLs)
                .disabled(player.recentURLs.isEmpty)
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

private struct HelpMenu: View {
    var body: some View {
        if let url = URL(string: "https://github.com/njvack/Sequence93") {
            Link("Sequence93 on GitHub", destination: url)
        }
    }
}
