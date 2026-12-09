import AVFoundation
import OpenMPTKit

/// Owns the `AVAudioEngine` and hosts one OpenMPTKit `Player` at a time.
///
/// All real-time work (rendering, control-command handling, per-tick state
/// snapshots, latency compensation) happens inside `Player`. This type only
/// manages the audio graph: it swaps the player's source node in and out and
/// keeps the player's presentation latency current when the output changes.
///
/// Main-actor isolated (the target default). No closure here runs on the
/// render thread; `Player.makeSourceNode()` builds that closure itself.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private(set) var player: Player?
    private var configObserver: (any NSObjectProtocol)?

    init() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleConfigurationChange()
            }
        }
    }

    isolated deinit {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
        }
    }

    /// Replaces the current player with `newPlayer`, which starts stopped
    /// (silent, at the beginning) until `resume()` is called on it.
    func setPlayer(_ newPlayer: Player?) throws {
        if let sourceNode {
            engine.detach(sourceNode)
        }
        sourceNode = nil
        player = newPlayer

        guard let newPlayer else {
            engine.stop()
            return
        }
        // Queued before the node exists, so it applies before the first
        // render and nothing plays until the user presses Play.
        newPlayer.stop()
        sourceNode = try newPlayer.attach(to: engine)
        if !engine.isRunning {
            try engine.start()
        }
        newPlayer.updatePresentationLatency(from: engine)
    }

    /// The output device or format changed. AVAudioEngine stops itself on a
    /// configuration change; restart it and re-read the output latency.
    private func handleConfigurationChange() {
        guard let player else { return }
        do {
            if !engine.isRunning {
                try engine.start()
            }
            player.updatePresentationLatency(from: engine)
        } catch {
            print("AudioEngine: failed to restart after configuration change: \(error)")
        }
    }
}
