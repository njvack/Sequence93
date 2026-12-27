import SwiftData
import SwiftUI

/// One song in the queue: whether it's playing or has been played, its title
/// and its file name.
struct QueueRow: View {
    let player: QueuePlayer
    let entry: PlaylistEntry

    var body: some View {
        HStack(spacing: 8) {
            statusIcon
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .lineLimit(1)
                if title != fileName {
                    Text(fileName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(isMissing ? .tertiary : .primary)
        .help(isMissing ? Text("This file can’t be found.") : Text(fileName))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(status)
    }

    private var fileName: String { entry.trackerFile?.displayName ?? "" }
    private var title: String { entry.trackerFile?.moduleTitle ?? fileName }
    private var isCurrent: Bool { player.queue.current?.id == entry.id }

    private var isMissing: Bool {
        guard let file = entry.trackerFile else {
            return true
        }
        return player.missingFiles.contains(file.contentHash)
    }

    @ViewBuilder
    private var statusIcon: some View {
        if isMissing {
            Image(systemName: "exclamationmark.triangle")
        } else if isCurrent {
            Image(systemName: player.session.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                .foregroundStyle(.tint)
        } else if player.queue.played.contains(entry.id) {
            Image(systemName: "circle.fill")
                .font(.system(size: 4))
                .foregroundStyle(.tertiary)
        }
    }

    private var status: Text {
        if isMissing {
            Text("File missing")
        } else if isCurrent {
            player.session.isPlaying ? Text("Playing") : Text("Current song")
        } else if player.queue.played.contains(entry.id) {
            Text("Played")
        } else {
            Text("")
        }
    }
}
