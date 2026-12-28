import SwiftUI

/// The toolbar popover: how the loaded song loops and sounds.
struct SongSettingsView: View {
    let player: QueuePlayer

    var body: some View {
        Form {
            SongLoopSettingsRows(player: player)
            Divider()
            SongSoundSettingsRows(player: player)
        }
        .padding()
        .frame(width: 400)
    }
}
