import SwiftData
import SwiftUI

/// The Playback and Queue menus.
struct PlaybackCommands: Commands {
    let player: QueuePlayer

    var body: some Commands {
        CommandMenu("Playback") {
            PlaybackMenu(player: player)
        }
        CommandMenu("Queue") {
            QueueMenu(player: player)
        }
    }
}

// These are views rather than inline menu content so that they track the
// observable state they read.

private struct PlaybackMenu: View {
    let player: QueuePlayer

    private static let volumeStep = 0.1

    var body: some View {
        @Bindable var queue = player.queue
        @Bindable var session = player.session

        Button(session.isPlaying ? "Pause" : "Play", action: player.togglePlayPause)
            .keyboardShortcut(.space, modifiers: [])
            .disabled(!player.canPlay)
        Button("Stop", action: player.stop)
            .keyboardShortcut(".")
            .disabled(session.info == nil)
        Divider()
        Button("Next Song", action: player.playNext)
            .keyboardShortcut(.rightArrow)
            .disabled(!queue.hasNext)
        Button("Previous Song", action: player.playPrevious)
            .keyboardShortcut(.leftArrow)
            .disabled(session.info == nil)
        Button("Next Order", action: player.goToNextOrder)
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            .disabled(session.info == nil)
        Button("Previous Order", action: player.goToPreviousOrder)
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            .disabled(session.info == nil)
        if session.subsongs.count > 1 {
            SubsongPicker(player: player)
        }
        Divider()
        Toggle("Shuffle", isOn: $queue.isShuffled)
        Picker("Repeat", selection: Binding(get: { queue.repeatMode }, set: player.setRepeatMode)) {
            Text("Off").tag(RepeatMode.off)
            Text("All").tag(RepeatMode.all)
            Text("One").tag(RepeatMode.one)
        }
        Button("Loop Settings…") { player.isShowingLoopSettings = true }
            .disabled(session.info == nil)
        Button("Sound Settings…") { player.isShowingSoundSettings = true }
            .disabled(session.info == nil)
        Divider()
        Button("Increase Volume") { session.volume = min(1, session.volume + Self.volumeStep) }
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
        Button("Decrease Volume") { session.volume = max(0, session.volume - Self.volumeStep) }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        Toggle("Mute", isOn: $session.isMuted)
    }
}

private struct QueueMenu: View {
    let player: QueuePlayer

    var body: some View {
        let queue = player.queue
        let selected = queue.entries.filter { queue.selection.contains($0.id) }

        Button("Play Selected Song") {
            if let entry = selected.first {
                player.play(entry)
            }
        }
        .disabled(selected.count != 1)
        Button("Show in Finder") {
            if let file = selected.first?.trackerFile ?? player.currentFile {
                player.showInFinder(file)
            }
        }
        .keyboardShortcut("r", modifiers: [.command, .shift])
        .disabled(selected.first?.trackerFile == nil && player.currentFile == nil)
        Divider()
        Button("Move Up", action: queue.moveSelectionUp)
            .keyboardShortcut(.upArrow)
            .disabled(!queue.canMoveSelectionUp)
        Button("Move Down", action: queue.moveSelectionDown)
            .keyboardShortcut(.downArrow)
            .disabled(!queue.canMoveSelectionDown)
        Divider()
        Button("Remove from Queue") { queue.remove(queue.selection) }
            .disabled(selected.isEmpty)
        Button("Clear Queue", action: queue.removeAll)
            .disabled(queue.entries.isEmpty)
    }
}
