import SwiftUI

/// What's playing, below the lists. Tapping it opens the whole player.
struct MiniPlayer: View {
    let player: QueuePlayer
    let open: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.songTitle ?? "")
                        .font(.headline)
                        .lineLimit(1)
                    Text(Duration.seconds(player.session.elapsedSeconds), format: .time(pattern: .minuteSecond))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityHint("Opens the player")
            PlayPauseButton(player: player)
                .font(.title2)
            Button("Next", systemImage: "forward.fill", action: player.playNext)
                .labelStyle(.iconOnly)
                .font(.title3)
                .disabled(!player.order.hasNext)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(SemanticColors.surface)
    }
}

struct PlayPauseButton: View {
    let player: QueuePlayer

    var body: some View {
        Button(
            player.session.isPlaying ? "Pause" : "Play",
            systemImage: player.session.isPlaying ? "pause.fill" : "play.fill",
            action: player.togglePlayPause
        )
        .labelStyle(.iconOnly)
        .contentTransition(.symbolEffect(.replace))
        .disabled(!player.canPlay)
    }
}
