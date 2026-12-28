import SwiftUI

/// Transport on the left, what's playing in the middle, playback options on
/// the right.
struct PlayerToolbar: ToolbarContent {
    let player: QueuePlayer

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            TransportButtons(player: player)
        }
        ToolbarItem(placement: .principal) {
            NowPlayingView(player: player)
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
            .disabled(!player.queue.hasNext)
            .help("Go to the next song")
    }
}

private struct PlaybackOptions: View {
    let player: QueuePlayer

    var body: some View {
        @Bindable var player = player
        @Bindable var queue = player.queue
        Toggle("Shuffle", systemImage: "shuffle", isOn: $queue.isShuffled)
            .help("Shuffle the queue")
        Toggle(isOn: repeatIsOn) {
            Label("Repeat", systemImage: queue.repeatMode == .one ? "repeat.1" : "repeat")
        }
        .help(repeatHelp)
        .accessibilityValue(repeatHelp)
        Button("Looping", systemImage: "infinity") {
            player.isShowingLoopSettings.toggle()
        }
        .disabled(player.session.info == nil)
        .help("Choose how this song loops")
        .popover(isPresented: $player.isShowingLoopSettings, arrowEdge: .bottom) {
            SongLoopSettingsView(player: player)
        }
        Button("Sound", systemImage: "slider.horizontal.3") {
            player.isShowingSoundSettings.toggle()
        }
        .disabled(player.session.info == nil)
        .help("Choose how this song sounds")
        .popover(isPresented: $player.isShowingSoundSettings, arrowEdge: .bottom) {
            SongSoundSettingsView(player: player)
        }
        VolumeControl(session: player.session)
    }

    /// Lit in both repeat modes; clicking steps through all three.
    private var repeatIsOn: Binding<Bool> {
        Binding(
            get: { player.queue.repeatMode != .off },
            set: { _ in player.setRepeatMode(player.queue.repeatMode.next) }
        )
    }

    private var repeatHelp: Text {
        switch player.queue.repeatMode {
        case .off: Text("Repeat is off")
        case .all: Text("Repeating the queue")
        case .one: Text("Repeating this song")
        }
    }
}

private struct VolumeControl: View {
    let session: PlayerSession

    var body: some View {
        @Bindable var session = session
        HStack(spacing: 4) {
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
            .controlSize(.small)
            .frame(width: 80)
            .help("Volume")
        }
        .padding(.horizontal, 6)
    }
}
