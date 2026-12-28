import SwiftUI

/// The Settings window: how songs play unless they have their own settings,
/// and where the library keeps them.
struct SettingsView: View {
    let player: QueuePlayer

    @AppStorage(SettingsTab.key) private var tab = SettingsTab.looping

    var body: some View {
        TabView(selection: $tab) {
            Tab("Looping", systemImage: "infinity", value: SettingsTab.looping) {
                DefaultLoopSettingsView(player: player)
                    .padding(20)
                    .frame(width: 420)
            }
            Tab("Sound", systemImage: "slider.horizontal.3", value: SettingsTab.sound) {
                DefaultSoundSettingsView(player: player)
                    .padding(20)
                    .frame(width: 420)
            }
            Tab("Library", systemImage: "music.note.list", value: SettingsTab.library) {
                LibrarySettingsView(player: player)
            }
        }
    }
}

/// Opens the Settings window at `tab`.
struct ChangeDefaultButton: View {
    let tab: SettingsTab

    @AppStorage(SettingsTab.key) private var selectedTab = SettingsTab.looping
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Change Default…") {
            selectedTab = tab
            openSettings()
        }
    }
}
