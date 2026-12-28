import SwiftData
import SwiftUI

/// The Playback and Playlist menus.
struct PlaybackCommands: Commands {
    let player: QueuePlayer

    var body: some Commands {
        CommandMenu("Playback") {
            PlaybackMenu(player: player)
        }
        CommandMenu("Playlist") {
            PlaylistMenu(player: player)
        }
    }
}

// These are views rather than inline menu content so that they track the
// observable state they read.

private struct PlaybackMenu: View {
    let player: QueuePlayer

    private static let volumeStep = 0.1

    var body: some View {
        @Bindable var order = player.order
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
            .disabled(!order.hasNext)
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
        Toggle("Shuffle", isOn: $order.isShuffled)
        Picker("Repeat", selection: Binding(get: { order.repeatMode }, set: player.setRepeatMode)) {
            Text("Off").tag(RepeatMode.off)
            Text("All").tag(RepeatMode.all)
            Text("One").tag(RepeatMode.one)
        }
        Button("Song Settings…") { player.isShowingSongSettings = true }
            .disabled(session.info == nil)
        Divider()
        Button("Increase Volume") { session.volume = min(1, session.volume + Self.volumeStep) }
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
        Button("Decrease Volume") { session.volume = max(0, session.volume - Self.volumeStep) }
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        Toggle("Mute", isOn: $session.isMuted)
    }
}

/// Acts on the list that the sidebar shows, and its selected songs.
private struct PlaylistMenu: View {
    let player: QueuePlayer

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let list = player.playlists.shown
        let selected = list.entries.filter { list.selection.contains($0.id) }

        Button("Play Selected Song") {
            if let entry = selected.first {
                player.play(entry, in: list)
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
        Button("Add Files…") {
            let urls = ModuleFile.chooseWithOpenPanel()
            Task { await player.add(urls, to: list) }
        }
        AddToPlaylistMenu(player: player, files: selected.compactMap(\.trackerFile))
            .disabled(selected.isEmpty)
        Button("Move Up", action: list.moveSelectionUp)
            .keyboardShortcut(.upArrow)
            .disabled(!list.canMoveSelectionUp)
        Button("Move Down", action: list.moveSelectionDown)
            .keyboardShortcut(.downArrow)
            .disabled(!list.canMoveSelectionDown)
        Button("Remove Songs") { list.remove(list.selection) }
            .disabled(selected.isEmpty)
        Button("Remove All Songs", action: list.removeAll)
            .disabled(list.entries.isEmpty)
        Divider()
        Button("Play Playlist") { player.play(list) }
            .disabled(list.entries.isEmpty)
        Button("Rename Playlist…") {
            openWindow(id: Sequence93App.mainWindowID)
            player.playlistPrompts.rename(list)
        }
        .disabled(list.isQueue)
        Button("Delete Playlist…") {
            openWindow(id: Sequence93App.mainWindowID)
            player.playlistPrompts.delete(list)
        }
        .disabled(list.isQueue)
    }
}
