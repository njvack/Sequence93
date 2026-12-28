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
