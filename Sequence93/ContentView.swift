import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import SwiftModCore

struct ContentView: View {
    @Environment(AudioPlayer.self) private var audioPlayer

    var body: some View {
        NavigationSplitView {
            Text("Playlist")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                Text(audioPlayer.currentModule?.title ?? "No file loaded")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                PositionView(
                    order: audioPlayer.orderIndex,
                    pattern: audioPlayer.patternIndex,
                    row: audioPlayer.rowIndex
                )
                .opacity(audioPlayer.currentModule != nil ? 1 : 0)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button(action: openFile) {
                    Label("Open", systemImage: "folder")
                }
                .keyboardShortcut("o", modifiers: .command)
                Divider()
                Button(action: { audioPlayer.stop() }) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .disabled(!audioPlayer.isPlaying)
                Button(action: togglePlayPause) {
                    Label(
                        audioPlayer.isPlaying ? "Pause" : "Play",
                        systemImage: audioPlayer.isPlaying ? "pause.fill" : "play.fill"
                    )
                }
                .disabled(audioPlayer.currentModule == nil)
            }
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "mod")!]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? audioPlayer.load(url)
    }

    private func togglePlayPause() {
        if audioPlayer.isPlaying {
            audioPlayer.pause()
        } else {
            audioPlayer.play()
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
        .environment(AudioPlayer())
        .modelContainer(for: Item.self, inMemory: true)
}
