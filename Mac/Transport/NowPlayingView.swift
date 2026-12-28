import OpenMPTKit
import SwiftUI

/// Song title and details above a scrubber, in the middle of the toolbar.
struct NowPlayingView: View {
    let player: QueuePlayer
    /// Leaves out the details, so that the toolbar's buttons fit beside it.
    let isCompact: Bool

    /// The main column has to be this wide for the details and every button.
    nonisolated static let fullLayoutWidth: CGFloat = 980

    var body: some View {
        Group {
            if let info = player.session.info {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(player.songTitle ?? "")
                            .font(Typography.songTitle)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if player.session.subsongs.count > 1 {
                            SubsongMenu(player: player)
                                .font(.caption)
                                .fixedSize()
                        }
                        if !isCompact {
                            SongDetails(session: player.session, info: info)
                        }
                    }
                    Scrubber(player: player, duration: player.session.durationSeconds)
                }
            } else {
                Text("Sequence93")
                    .font(Typography.songTitle)
                    .foregroundStyle(.secondary)
            }
        }
        // The toolbar gives this its ideal width, whatever room there is.
        .frame(minWidth: 250, idealWidth: isCompact ? 250 : 420, maxWidth: 520)
        .padding(.horizontal, 12)
    }
}

/// Format, tempo and place in the order list.
private struct SongDetails: View {
    let session: PlayerSession
    let info: ModuleInfo

    var body: some View {
        HStack(spacing: 8) {
            Text(info.type.uppercased())
            Text("\(session.tempo) BPM")
            Text("Order \(session.orderIndex + 1)/\(session.lastOrder + 1)")
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .fixedSize()
    }
}

private struct Scrubber: View {
    let player: QueuePlayer
    let duration: Double

    /// Where the thumb is while it's being dragged. The song only moves when
    /// it's let go.
    @State private var dragged: Double?

    var body: some View {
        HStack(spacing: 6) {
            Text(time(position))
            Slider(value: value, in: 0...max(duration, 1)) {
                Text("Position")
            } onEditingChanged: { isEditing in
                if isEditing {
                    dragged = position
                } else if let target = dragged {
                    dragged = nil
                    player.seek(toSeconds: target)
                }
            }
            .labelsHidden()
            .controlSize(.mini)
            .accessibilityValue(Text("\(time(position)) of \(time(duration))"))
            Text(time(duration))
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private var position: Double {
        dragged ?? min(Double(player.session.elapsedSeconds), duration)
    }

    private var value: Binding<Double> {
        Binding(get: { position }, set: { dragged = $0 })
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
