import SwiftUI

@main
struct Sequence93App: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        // One player, so one window.
        Window("Sequence93", id: Self.mainWindowID) {
            ContentView(player: appDelegate.player)
                .environment(appDelegate.player.session)
        }
        .defaultSize(width: 1200, height: 760)
        .commands {
            FileCommands(player: appDelegate.player)
            PlaybackCommands(player: appDelegate.player)
            SidebarCommands()
            InspectorCommands()
            ToolbarCommands()
            PatternViewCommands()
        }
        Settings {
            DefaultLoopSettingsView(player: appDelegate.player)
        }
    }
}
