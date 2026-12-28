import SwiftUI

/// The Settings window: how songs play unless they have their own settings,
/// and whether the library copies them.
struct SettingsView: View {
    let player: QueuePlayer

    @AppStorage(SettingsTab.key) private var tab = SettingsTab.looping

    var body: some View {
        TabView(selection: $tab) {
            Tab("Looping", systemImage: "infinity", value: SettingsTab.looping) {
                DefaultLoopSettingsView(player: player)
            }
            Tab("Sound", systemImage: "slider.horizontal.3", value: SettingsTab.sound) {
                DefaultSoundSettingsView(player: player)
            }
            Tab("Library", systemImage: "music.note.list", value: SettingsTab.library) {
                LibrarySettingsView(player: player)
            }
        }
    }
}

enum SettingsTab: String {
    case looping
    case sound
    case library

    static let key = "settingsTab"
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
