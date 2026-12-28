import SwiftUI

@main
struct Sequence93App: App {
    static let mainWindowID = "main"
    static let playerStateWindowID = "playerState"

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        // One player, so one window.
        Window("Sequence93", id: Self.mainWindowID) {
            ContentView(player: appDelegate.player)
                .environment(appDelegate.player.session)
        }
        .defaultSize(width: 1200, height: 760)
        .commands {
            FileCommands(player: appDelegate.player, recentFiles: appDelegate.recentFiles)
            PlaybackCommands(player: appDelegate.player)
            SidebarCommands()
            InspectorCommands()
            ToolbarCommands()
            PatternViewCommands()
        }
        Window("Player State", id: Self.playerStateWindowID) {
            PlayerStateView(session: appDelegate.player.session)
        }
        .defaultSize(width: 1000, height: 420)
        .defaultLaunchBehavior(.suppressed)
        .keyboardShortcut("i", modifiers: [.command, .option])
        Settings {
            SettingsView(player: appDelegate.player)
        }
    }
}
