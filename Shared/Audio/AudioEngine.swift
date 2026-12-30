import AVFoundation
import OpenMPTKit
import OSLog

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
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "audio")
    private let engine = AVAudioEngine()
    /// Whether audio should be running. The engine's own flag goes false when
    /// the output device changes.
    private var isStarted = false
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

    /// Output gain, 0...1. Kept here until there's a player, because touching
    /// the mixer sets up the output hardware.
    var volume: Float = 1 {
        didSet {
            if player != nil {
                engine.mainMixerNode.outputVolume = volume
            }
        }
    }

    /// Replaces the current player with `newPlayer`, which starts stopped
    /// (silent, at the beginning) until `resume()` is called on it. The engine
    /// stays paused until `start()`.
    func setPlayer(_ newPlayer: Player) throws {
        pause()
        // Queued before the node exists, so it applies before the first
        // render and nothing plays until the user presses Play.
        newPlayer.stop()
        let newNode = try newPlayer.attach(to: engine)
        if let sourceNode {
            engine.detach(sourceNode)
        }
        engine.mainMixerNode.outputVolume = volume
        sourceNode = newNode
        player = newPlayer
    }

    /// Starts pulling audio from the player, if it isn't already.
    func start() throws {
        guard let player, !engine.isRunning else {
            return
        }
        try engine.start()
        isStarted = true
        player.updatePresentationLatency(from: engine)
    }

    /// Reads the output's latency again. For a change of speaker, which
    /// doesn't always change the engine's configuration. If the engine is
    /// paused, the next `start()` does this.
    func updatePresentationLatency() {
        guard isStarted else {
            return
        }
        player?.updatePresentationLatency(from: engine)
    }

    /// Stops pulling audio, which lets the output hardware idle.
    func pause() {
        isStarted = false
        engine.pause()
    }
}

// MARK: - Private

private extension AudioEngine {
    /// The output device or format changed. AVAudioEngine stops itself on a
    /// configuration change; restart it if it was running, and re-read the
    /// output latency. If it was paused, the next `start()` does that.
    func handleConfigurationChange() {
        guard isStarted else {
            return
        }
        do {
            try start()
        } catch {
            Self.logger.error("Couldn't restart after a configuration change: \(error)")
        }
    }
}
