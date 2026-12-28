import SwiftUI

/// Transport on the left, what's playing in the middle, playback options on
/// the right.
struct PlayerToolbar: ToolbarContent {
    let player: QueuePlayer
    let isCompact: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            TransportButtons(player: player)
        }
        ToolbarItem(placement: .principal) {
            NowPlayingView(player: player, isCompact: isCompact)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            PlaybackOptions(player: player)
        }
    }
}

private struct TransportButtons: View {
    let player: QueuePlayer

    var body: some View {
        Button("Previous", systemImage: "backward.fill", action: player.playPrevious)
            .disabled(player.session.info == nil)
            .help("Go to the start of the song, or to the previous song")
        Button(
            player.session.isPlaying ? "Pause" : "Play",
            systemImage: player.session.isPlaying ? "pause.fill" : "play.fill",
            action: player.togglePlayPause
        )
        .disabled(!player.canPlay)
        .help(player.session.isPlaying ? Text("Pause") : Text("Play"))
        Button("Stop", systemImage: "stop.fill", action: player.stop)
            .disabled(player.session.info == nil)
            .help("Stop and go back to the start")
        Button("Next", systemImage: "forward.fill", action: player.playNext)
            .disabled(!player.order.hasNext)
            .help("Go to the next song")
    }
}

private struct PlaybackOptions: View {
    let player: QueuePlayer

    var body: some View {
        @Bindable var player = player
        @Bindable var order = player.order
        Toggle("Shuffle", systemImage: "shuffle", isOn: $order.isShuffled)
            .help("Shuffle the songs")
        Toggle(isOn: repeatIsOn) {
            Label("Repeat", systemImage: order.repeatMode == .one ? "repeat.1" : "repeat")
        }
        .help(repeatHelp)
        .accessibilityValue(repeatHelp)
        Button("Song Settings", systemImage: "slider.horizontal.3") {
            player.isShowingSongSettings.toggle()
        }
        .disabled(player.session.info == nil)
        .help("Choose how this song loops and sounds")
        .popover(isPresented: $player.isShowingSongSettings, arrowEdge: .bottom) {
            SongSettingsView(player: player)
        }
        VolumeControl(session: player.session)
    }

    /// Lit in both repeat modes; clicking steps through all three.
    private var repeatIsOn: Binding<Bool> {
        Binding(
            get: { player.order.repeatMode != .off },
            set: { _ in player.setRepeatMode(player.order.repeatMode.next) }
        )
    }

    private var repeatHelp: Text {
        switch player.order.repeatMode {
        case .off: Text("Repeat is off")
        case .all: Text("Repeating all songs")
        case .one: Text("Repeating this song")
        }
    }
}

/// One button, so that it fits when the window is narrow. The slider is in its
/// popover.
private struct VolumeControl: View {
    let session: PlayerSession

    @State private var isShowingSlider = false

    var body: some View {
        Button("Volume", systemImage: symbol) {
            isShowingSlider.toggle()
        }
        .help("Volume")
        .popover(isPresented: $isShowingSlider, arrowEdge: .bottom) {
            VolumeSlider(session: session)
        }
    }

    private var symbol: String {
        if session.isMuted || session.volume == 0 {
            return "speaker.slash.fill"
        }
        return session.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
    }
}

private struct VolumeSlider: View {
    let session: PlayerSession

    var body: some View {
        @Bindable var session = session
        HStack {
            Button(
                session.isMuted ? "Unmute" : "Mute",
                systemImage: session.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
            ) {
                session.isMuted.toggle()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(width: 20)
            .help(session.isMuted ? Text("Unmute") : Text("Mute"))
            Slider(value: $session.volume, in: 0...1) {
                Text("Volume")
            }
            .labelsHidden()
            .frame(width: 160)
        }
        .padding()
    }
}
