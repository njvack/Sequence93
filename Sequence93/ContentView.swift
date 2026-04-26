import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import SwiftModCore

struct ContentView: View {
    @Environment(PlayerSession.self) private var player

    var body: some View {
        NavigationSplitView {
            Text("Playlist")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                Text(player.currentModule?.title ?? "No file loaded")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                PositionView(
                    order: player.orderIndex,
                    pattern: player.patternIndex,
                    row: player.rowIndex
                )
                .opacity(player.currentModule != nil ? 1 : 0)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button(action: openFile) {
                    Label("Open", systemImage: "folder")
                }
                .keyboardShortcut("o", modifiers: .command)
                Divider()
                Button(action: { player.stop() }) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .disabled(!player.isPlaying)
                Button(action: togglePlayPause) {
                    Label(
                        player.isPlaying ? "Pause" : "Play",
                        systemImage: player.isPlaying ? "pause.fill" : "play.fill"
                    )
                }
                .disabled(player.currentModule == nil)
            }
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "mod")!]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? player.load(url)
    }

    private func togglePlayPause() {
        if player.isPlaying {
            player.pause()
        } else {
            player.play()
        }
    }
}

struct PositionView: View {
    let order: Int
    let pattern: Int
    let row: Int

    private let font = Font.custom("SF Mono", size: 11).weight(.medium)

    var body: some View {
        HStack(spacing: 24) {
            field("ORD", value: order)
            field("PAT", value: pattern)
            field("ROW", value: row)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .background(.ultraThinMaterial)
    }

    private func field(_ label: String, value: Int) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(String(format: "%02X", value))
                .font(font)
                .foregroundStyle(.primary)
        }
    }
}

#Preview("Playing") {
    PositionView(order: 3, pattern: 7, row: 42)
        .frame(width: 300)
}

#Preview("App") {
    ContentView()
        .environment(PlayerSession())
        .modelContainer(for: TrackerFile.self, inMemory: true)
}
