import SwiftUI

/// The app's settings: how songs play unless they have their own settings, and
/// where the library is.
struct SettingsScreen: View {
    let player: QueuePlayer

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                NavigationLink(value: SettingsTab.library) {
                    Label("Library", systemImage: "music.note.list")
                }
                NavigationLink(value: SettingsTab.looping) {
                    Label("Looping", systemImage: "infinity")
                }
                NavigationLink(value: SettingsTab.sound) {
                    Label("Sound", systemImage: "slider.horizontal.3")
                }
            }
            .navigationTitle("Settings")
            .settingsDestinations(for: player)
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
        // The sheet covers the view that would show them.
        .errorAlert(for: player)
    }
}

/// How the loaded song loops and sounds.
struct SongSettingsSheet: View {
    let player: QueuePlayer

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Looping") {
                    SongLoopSettingsRows(player: player)
                }
                Section("Sound") {
                    SongSoundSettingsRows(player: player)
                }
            }
            .navigationTitle("Song Settings")
            .navigationBarTitleDisplayMode(.inline)
            .settingsDestinations(for: player)
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Goes to the app's settings from a song's. Works in a stack that has
/// `settingsDestinations(for:)`.
struct ChangeDefaultButton: View {
    let tab: SettingsTab

    var body: some View {
        NavigationLink("Change Default…", value: tab)
    }
}

private extension View {
    func settingsDestinations(for player: QueuePlayer) -> some View {
        navigationDestination(for: SettingsTab.self) { tab in
            Group {
                switch tab {
                case .looping:
                    DefaultLoopSettingsView(player: player)
                        .navigationTitle("Looping")
                case .sound:
                    DefaultSoundSettingsView(player: player)
                        .navigationTitle("Sound")
                case .library:
                    LibrarySettingsView(player: player)
                        .navigationTitle("Library")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
