import SwiftUI

/// The Settings window's Library tab.
struct LibrarySettingsView: View {
    let player: QueuePlayer

    var body: some View {
        @Bindable var player = player
        Form {
            Toggle("Copy songs into the library", isOn: $player.isCopyingSongs)
            Text("Copied songs play even if you move or delete their files. Turning this off doesn’t remove copies you already have. \(Image(systemName: SongRow.copiedSymbol)) marks songs that have been copied.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 420)
    }
}
