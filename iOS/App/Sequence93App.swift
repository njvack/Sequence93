import SwiftUI

@main
struct Sequence93App: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        let player = appDelegate.player
        WindowGroup {
            RootView(player: player)
                .environment(player.session)
                .onOpenURL { url in
                    Task { await player.open([url]) }
                }
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .active:
                // The folder may have changed in Files or on another device.
                Task { await player.refreshFolder() }
            case .background:
                // iOS can end the app at any time from here on.
                player.session.updatePlaybackState()
                player.saveLastPosition()
            default:
                break
            }
        }
    }
}
