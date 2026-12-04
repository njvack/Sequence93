import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import OpenMPTKit

struct ContentView: View {
    @Environment(PlayerSession.self) private var player

    var body: some View {
        NavigationSplitView {
            Text("Playlist")
                .foregroundStyle(SemanticColors.textTertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(SemanticColors.surface)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                if let module = player.currentModule {
                    ChannelHeaderView(module: module)
                        .frame(height: 72)
                    PatternGridView(module: module)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text("No file loaded")
                        .foregroundStyle(SemanticColors.textTertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(SemanticColors.bg)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button(action: openFile) {
                    Label("Open", systemImage: "folder")
                }
                .keyboardShortcut("o", modifiers: .command)
                .buttonStyle(.glass)
                Divider()
                Button(action: { player.stop() }) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .disabled(!player.isPlaying)
                .buttonStyle(.glass)
                Button(action: togglePlayPause) {
                    Label(
                        player.isPlaying ? "Pause" : "Play",
                        systemImage: player.isPlaying ? "pause.fill" : "play.fill"
                    )
                }
                .disabled(player.currentModule == nil)
                .buttonStyle(.glass)
            }
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        // All formats libopenmpt can play. UTType(filenameExtension:) returns nil for
        // extensions the system doesn't know, so we compactMap rather than force-unwrap.
        let extensions = [
            "mod", "s3m", "xm", "it", "mptm", "mo3", "mtm", "umx",
            "669", "amf", "ams", "dbm", "dmf", "dsm", "far", "gdm",
            "imf", "j2b", "mdl", "med", "okta", "psm", "ptm", "stm",
            "ult", "wow", "sfx", "sfx2", "fc", "fc13", "fc14",
        ]
        panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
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
        .glassPill()
    }

    private func field(_ label: String, value: Int) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(SemanticColors.textTertiary)
            Text(String(format: "%02X", value))
                .font(font)
                .foregroundStyle(SemanticColors.textPrimary)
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
