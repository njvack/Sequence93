import SwiftData
import UIKit

/// Owns the player, so that it's there whenever iOS starts the app.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let player: QueuePlayer
    private let audioSession = AudioSession()

    override init() {
        do {
            player = try QueuePlayer(
                container: ModelContainer.appContainer(),
                deviceName: UIDevice.current.name
            )
        } catch {
            fatalError("Could not open the library: \(error)")
        }
        super.init()
        player.delegate = self
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // First, because finding the place in the last song runs the audio
        // engine for a moment.
        audioSession.start(for: player)
        player.activate()
        return true
    }
}

// MARK: - QueuePlayerDelegate

extension AppDelegate: QueuePlayerDelegate {
    func queuePlayer(_ player: QueuePlayer, didAdd urls: [URL]) {}

    func queuePlayerNeedsPreparation(_ player: QueuePlayer) -> Bool { !audioSession.isActive }

    func queuePlayerPrepareToPlay(_ player: QueuePlayer) async throws {
        try await audioSession.activate()
    }
}
