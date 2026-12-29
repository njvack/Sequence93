import AppKit
import SwiftData

/// Owns the player, and handles what SwiftUI has no scene for: files opened
/// from Finder, the Dock menu, and playing on with the window closed.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let player: QueuePlayer
    let recentFiles = RecentFiles()
    private let spaceBarMonitor = SpaceBarMonitor()

    override init() {
        do {
            player = try QueuePlayer(
                container: ModelContainer.appContainer(),
                deviceName: Host.current().localizedName ?? "Mac"
            )
        } catch {
            fatalError("Could not open the library: \(error)")
        }
        super.init()
        player.delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        player.activate()
        spaceBarMonitor.start(action: player.togglePlayPause)
    }

    /// The user may have been changing the library folder in Finder.
    func applicationDidBecomeActive(_ notification: Notification) {
        Task { await player.refreshFolder() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { await player.open(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        player.saveLastPosition()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if let title = player.songTitle {
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(.separator())
        }
        let isPlaying = player.session.isPlaying
        addItem(
            isPlaying ? String(localized: "Pause") : String(localized: "Play"),
            #selector(togglePlayPause),
            isEnabled: player.canPlay,
            to: menu
        )
        addItem(String(localized: "Next Song"), #selector(playNext), isEnabled: player.order.hasNext, to: menu)
        addItem(
            String(localized: "Previous Song"),
            #selector(playPrevious),
            isEnabled: player.session.info != nil,
            to: menu
        )
        return menu
    }
}

// MARK: - QueuePlayerDelegate

extension AppDelegate: QueuePlayerDelegate {
    func queuePlayer(_ player: QueuePlayer, didAdd urls: [URL]) {
        recentFiles.note(urls)
    }

    func queuePlayerNeedsPreparation(_ player: QueuePlayer) -> Bool { false }

    func queuePlayerPrepareToPlay(_ player: QueuePlayer) {}
}

// MARK: - Private

private extension AppDelegate {
    func addItem(_ title: String, _ action: Selector, isEnabled: Bool, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = isEnabled
    }

    @objc func togglePlayPause() { player.togglePlayPause() }
    @objc func playNext() { player.playNext() }
    @objc func playPrevious() { player.playPrevious() }
}
