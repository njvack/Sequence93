import OpenMPTKit
import OSLog
import SwiftUI

/// A song in Quick Look: playback controls, the pattern view and, where
/// there's room, the song inspector.
struct SongPreview: View {
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "quicklook")
    /// Narrower than this, as in Finder's preview pane, there's no inspector,
    /// and channels are lanes rather than columns.
    private nonisolated static let fullLayoutWidth: CGFloat = 640
    private static let inspectorWidth: CGFloat = 260

    let session: PlayerSession
    let fileName: String

    @State private var isCompact = true
    @State private var playbackFailed = false

    var body: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            if let info = session.info {
                HStack(spacing: 0) {
                    PatternArea(
                        info: info,
                        subsong: session.subsongIndex,
                        maxTrackerChannels: isCompact ? 0 : TimelineLayout.automaticTimelineChannelThreshold
                    )
                    if !isCompact {
                        Divider()
                        SongInspector(session: session)
                            .frame(width: Self.inspectorWidth)
                    }
                }
            }
        }
        .environment(session)
        .background(SemanticColors.bg)
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width < Self.fullLayoutWidth
        } action: { isCompact in
            self.isCompact = isCompact
        }
        // The palette in Design/ is dark only.
        .preferredColorScheme(.dark)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button(
                session.isPlaying ? "Pause" : "Play",
                systemImage: session.isPlaying ? "pause.fill" : "play.fill",
                action: togglePlayPause
            )
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typography.songTitle)
                    .lineLimit(1)
                if playbackFailed {
                    Text("Can’t play audio")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Scrubber(session: session) { session.seek(toSeconds: $0) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var title: String {
        let title = session.info?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? fileName : title
    }

    private func togglePlayPause() {
        guard !session.isPlaying else {
            session.pause()
            return
        }
        do {
            try session.play()
            playbackFailed = false
        } catch {
            Self.logger.error("Couldn't start audio: \(error)")
            playbackFailed = true
        }
    }
}
