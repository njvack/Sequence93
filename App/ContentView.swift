import SwiftData
import SwiftUI

/// The main window: queue, pattern view and song inspector.
struct ContentView: View {
    let player: QueuePlayer

    @SceneStorage("isInspectorPresented") private var isInspectorPresented = true

    var body: some View {
        NavigationSplitView {
            QueueSidebar(player: player)
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 400)
        } detail: {
            VStack(spacing: 0) {
                if let info = player.session.info {
                    ChannelHeaderView(info: info)
                        .frame(height: 72)
                    PatternGridView(info: info)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    NoSongView(player: player)
                }
            }
            .frame(minWidth: 400, minHeight: 300)
            .toolbar {
                PlayerToolbar(player: player)
            }
            .toolbar(removing: .title)
        }
        .inspector(isPresented: $isInspectorPresented) {
            SongInspector(session: player.session)
                .inspectorColumnWidth(min: 180, ideal: 240, max: 400)
                .toolbar {
                    Spacer()
                    Button("Inspector", systemImage: "sidebar.trailing") {
                        isInspectorPresented.toggle()
                    }
                    .help("Show or hide the inspector")
                }
        }
        .navigationTitle(player.songTitle ?? "Sequence93")
        // Drops on the queue itself land where they're dropped; see QueueSidebar.
        .dropDestination(for: URL.self) { urls, _ in
            Task { await player.open(urls) }
            return !urls.isEmpty
        }
        .alert(
            player.error?.title ?? "",
            isPresented: errorIsPresented,
            presenting: player.error
        ) { _ in
            Button("OK") {}
        } message: { error in
            Text(error.failureReason ?? "")
        }
        // The palette in Design/ is dark only.
        .preferredColorScheme(.dark)
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { player.error != nil },
            set: { if !$0 { player.error = nil } }
        )
    }
}

private struct NoSongView: View {
    let player: QueuePlayer

    var body: some View {
        ContentUnavailableView {
            Label("No Song Loaded", systemImage: "music.quarternote.3")
        } description: {
            Text("Drop MOD, S3M, XM or IT files here, or open them from the File menu.")
        } actions: {
            Button("Open…") {
                let urls = ModuleFile.chooseWithOpenPanel()
                Task { await player.open(urls) }
            }
        }
        .background(SemanticColors.bg)
    }
}
