import Foundation
import Observation
import OpenMPTKit

/// The UI's view of playback. Main-actor isolated (the target default).
///
/// Holds the loaded module's `ModuleInfo` (metadata and pattern data, safe to
/// read from any thread) and mirrors the `Player`'s audible-now state once per
/// display frame via `updatePlaybackState()`.
@Observable
final class PlayerSession {
    /// Metadata and pattern data for the loaded module.
    private(set) var info: ModuleInfo?
    private(set) var isPlaying = false

    /// Coarse position. Only reassigned when it changes, so SwiftUI views that
    /// read these re-render once per row rather than once per frame.
    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0

    /// Last sample (or instrument, for instrument-mode modules) heard on each
    /// channel, 1-based. Sticky: keeps the previous value after the voice stops.
    private(set) var lastInstrumentPerChannel: [Int?] = []

    /// The most recent failure from `open(_:)` or `open(dropped:)`, for the UI
    /// to show. Set it to nil to dismiss.
    var loadError: AppError?

    /// Full state from the last `updatePlaybackState()`, including tick
    /// progress, VU and voice state. Not observed: per-frame consumers
    /// (pattern grid, scopes) read it on their own display-link tick.
    @ObservationIgnored private(set) var playbackState: PlaybackState?

    @ObservationIgnored private let audioEngine = AudioEngine()
    private var player: Player? { audioEngine.player }

    func load(_ url: URL) throws {
        let newPlayer = try Player(url: url)
        newPlayer.setRepeatCount(0)
        try audioEngine.setPlayer(newPlayer)
        info = newPlayer.info
        isPlaying = false
        playbackState = nil
        setPosition(order: 0, pattern: newPlayer.info.orders.first ?? 0, row: 0)
        lastInstrumentPerChannel = Array(repeating: nil, count: newPlayer.info.numChannels)
    }

    /// Loads `url`, recording any failure in `loadError` instead of throwing.
    func open(_ url: URL) {
        do {
            try load(url)
        } catch {
            loadError = .loadFailed(url: url, underlying: error)
        }
    }

    /// Opens the first supported file among dropped `urls`. If none is
    /// supported, records `.unsupportedFile` for the first one.
    func open(dropped urls: [URL]) {
        guard let url = urls.first(where: ModuleFile.isSupported) else {
            if let first = urls.first {
                loadError = .unsupportedFile(url: first)
            }
            return
        }
        open(url)
    }

    func play() {
        guard let player else { return }
        if playbackState?.hasEnded == true {
            player.seek(toSeconds: 0)
        }
        player.resume()
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func stop() {
        player?.stop()
        isPlaying = false
        setPosition(order: 0, pattern: info?.orders.first ?? 0, row: 0)
    }

    /// Call once per display frame to sync observable state with what is audible.
    func updatePlaybackState() {
        guard let player, let info else { return }
        let state = player.state
        playbackState = state

        setPosition(order: state.order, pattern: state.pattern, row: state.row)
        if state.hasEnded, isPlaying {
            isPlaying = false
        }

        let useInstruments = !info.instrumentNames.isEmpty
        var instruments = lastInstrumentPerChannel
        for voice in state.voices {
            guard voice.isActive, let ch = voice.channel, instruments.indices.contains(ch) else { continue }
            if let index = useInstruments ? voice.instrument : voice.sample {
                instruments[ch] = index
            }
        }
        if instruments != lastInstrumentPerChannel {
            lastInstrumentPerChannel = instruments
        }
    }

    private func setPosition(order: Int, pattern: Int, row: Int) {
        if orderIndex != order { orderIndex = order }
        if patternIndex != pattern { patternIndex = pattern }
        if rowIndex != row { rowIndex = row }
    }
}
