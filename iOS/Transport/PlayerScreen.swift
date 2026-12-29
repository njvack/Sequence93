import SwiftUI

/// The whole player: patterns, the place in the song and the transport.
struct PlayerScreen: View {
    let player: QueuePlayer

    /// A channel narrower than this can't fit its cells.
    private nonisolated static let minChannelWidth: CGFloat = 84

    @State private var isShowingInfo = false
    @State private var trackerChannels = 4
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var player = player
        NavigationStack {
            VStack(spacing: 0) {
                if let info = player.session.info {
                    PatternArea(
                        info: info,
                        subsong: player.session.subsongIndex,
                        maxTrackerChannels: trackerChannels
                    )
                } else {
                    ContentUnavailableView("No Song", systemImage: "music.quarternote.3")
                        .frame(maxHeight: .infinity)
                }
                PlayerControls(player: player)
            }
            .background(SemanticColors.bg)
            .onGeometryChange(for: Int.self) { geometry in
                Int((geometry.size.width - PatternGridDrawing.rowNumWidth) / Self.minChannelWidth)
            } action: { count in
                trackerChannels = min(count, TimelineLayout.automaticTimelineChannelThreshold)
            }
            .navigationTitle(player.songTitle ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "chevron.down") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Song Info", systemImage: "info.circle") { isShowingInfo = true }
                    Button("Song Settings", systemImage: "slider.horizontal.3") {
                        player.isShowingSongSettings = true
                    }
                    PlayerMenu(player: player)
                }
            }
        }
        .sheet(isPresented: $isShowingInfo) {
            SongInfoSheet(session: player.session)
        }
        .sheet(isPresented: $player.isShowingSongSettings) {
            SongSettingsSheet(player: player)
        }
        .errorAlert(for: player)
        .preferredColorScheme(.dark)
    }
}

private struct PlayerControls: View {
    let player: QueuePlayer

    var body: some View {
        VStack(spacing: 16) {
            Scrubber(session: player.session) { player.seek(toSeconds: $0) }
            HStack(spacing: 44) {
                Button("Previous", systemImage: "backward.fill", action: player.playPrevious)
                    .font(.title)
                PlayPauseButton(player: player)
                    .font(.system(size: 44))
                    .frame(width: 56, height: 56)
                Button("Next", systemImage: "forward.fill", action: player.playNext)
                    .font(.title)
                    .disabled(!player.order.hasNext)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                AirPlayButton()
                    .frame(width: 44, height: 44)
            }
        }
        .padding()
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(SemanticColors.surface)
    }
}

/// How the list plays, and what the pattern view shows.
private struct PlayerMenu: View {
    let player: QueuePlayer

    @AppStorage(PatternLayoutPreference.storageKey) private var layout = PatternLayoutPreference.automatic
    @AppStorage(TimelineLayout.zoomStorageKey) private var zoom = TimelineLayout.defaultZoom

    var body: some View {
        @Bindable var order = player.order
        Menu("More", systemImage: "ellipsis") {
            Toggle("Shuffle", systemImage: "shuffle", isOn: $order.isShuffled)
            Picker("Repeat", systemImage: "repeat", selection: Binding(get: { order.repeatMode }, set: player.setRepeatMode)) {
                Text("Off").tag(RepeatMode.off)
                Text("All").tag(RepeatMode.all)
                Text("One").tag(RepeatMode.one)
            }
            .pickerStyle(.menu)
            if player.session.subsongs.count > 1 {
                SubsongPicker(player: player)
                    .pickerStyle(.menu)
            }
            Divider()
            Picker("Pattern Layout", systemImage: "rectangle.split.3x1", selection: $layout) {
                Text("Automatic").tag(PatternLayoutPreference.automatic)
                Text("Tracker").tag(PatternLayoutPreference.tracker)
                Text("Timeline").tag(PatternLayoutPreference.timeline)
            }
            .pickerStyle(.menu)
            VisualsMenu()
            Button("Zoom In Timeline", systemImage: "plus.magnifyingglass") {
                zoom = TimelineLayout.zoomedIn(from: zoom)
            }
            Button("Zoom Out Timeline", systemImage: "minus.magnifyingglass") {
                zoom = TimelineLayout.zoomedOut(from: zoom)
            }
        }
    }
}

private struct SongInfoSheet: View {
    let session: PlayerSession

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SongInspector(session: session)
                .navigationTitle("Song Info")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Done") { dismiss() }
                }
        }
        .presentationDetents([.medium, .large])
    }
}
