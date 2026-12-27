import Foundation
import Observation
import OpenMPTKit
import OSLog

/// Told about things that happen in the audio rather than in the UI. These
/// arrive even when no window is open.
protocol PlayerSessionDelegate: AnyObject {
    func playerSessionDidFinishSong(_ session: PlayerSession)
    func playerSessionDidSeek(_ session: PlayerSession, toSeconds seconds: Double)
}

/// The UI's view of playback. Main-actor isolated (the target default).
///
/// Holds the loaded module's `ModuleInfo` (metadata and pattern data, safe to
/// read from any thread) and mirrors the `Player`'s audible-now state once per
/// display frame via `updatePlaybackState()`.
@Observable
final class PlayerSession {
    /// Metadata and pattern data for the loaded module.
    private(set) var info: ModuleInfo?
    /// Every row of the song in the order it plays, and where it loops.
    private(set) var timeline: SongTimeline?
    private(set) var isPlaying = false

    /// Coarse position. Only reassigned when it changes, so SwiftUI views that
    /// read these re-render once per row rather than once per frame.
    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0
    /// Whole seconds into the song, counting repeats unless it loops forever.
    private(set) var elapsedSeconds: Int = 0
    /// The song's tempo setting, which trackers call BPM.
    private(set) var tempo: Int = 0

    /// Last sample (or instrument, for instrument-mode modules) heard on each
    /// channel, 1-based. Sticky: keeps the previous value after the voice stops.
    private(set) var lastInstrumentPerChannel: [Int?] = []
    /// 1-based samples and instruments sounding now.
    private(set) var activeSamples: Set<Int> = []
    private(set) var activeInstruments: Set<Int> = []

    /// What happens at the song's loop point.
    var looping = Looping.once {
        didSet { applyLooping() }
    }

    /// 0...1.
    var volume: Double {
        didSet {
            defaults.set(volume, forKey: Self.volumeKey)
            applyVolume()
        }
    }

    var isMuted = false {
        didSet { applyVolume() }
    }

    /// Full state from the last `updatePlaybackState()`, including tick
    /// progress, VU and voice state. Not observed: per-frame consumers
    /// (pattern grid, scopes) read it on their own display-link tick.
    @ObservationIgnored private(set) var playbackState: PlaybackState?

    @ObservationIgnored weak var delegate: (any PlayerSessionDelegate)?

    private static let volumeKey = "volume"
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "session")
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let audioEngine = AudioEngine()
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    /// Seeks sent to the player that haven't taken effect yet.
    @ObservationIgnored private var pendingSeeks = 0
    private var player: Player? { audioEngine.player }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        volume = defaults.object(forKey: Self.volumeKey) as? Double ?? 1
        applyVolume()
    }

    isolated deinit {
        eventTask?.cancel()
    }

    /// Loads a module, stopped at the beginning. If it fails, whatever was
    /// loaded before is still there.
    func load(_ url: URL) throws {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let newPlayer = try Player(url: url)
        try audioEngine.setPlayer(newPlayer)
        pendingSeeks = 0
        eventTask?.cancel()
        eventTask = Task { [weak self, events = newPlayer.events] in
            for await event in events {
                guard !Task.isCancelled else {
                    return
                }
                self?.handle(event)
            }
        }
        applyLooping()

        info = newPlayer.info
        timeline = newPlayer.info.timeline()
        isPlaying = false
        playbackState = nil
        setPosition(order: 0, pattern: newPlayer.info.orders.first ?? 0, row: 0)
        elapsedSeconds = 0
        tempo = Int(newPlayer.state.tempo.rounded())
        lastInstrumentPerChannel = Array(repeating: nil, count: newPlayer.info.numChannels)
        activeSamples = []
        activeInstruments = []
    }

    /// Plays from the current position. Throws if audio output can't start.
    func play() throws {
        guard let player else {
            return
        }
        try audioEngine.start()
        player.resume()
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func stop() {
        guard let player else {
            return
        }
        player.stop()
        // `Player.stop()` does nothing if it's already stopped, so rewind in
        // case the user moved the playhead since.
        seek(toSeconds: 0)
        isPlaying = false
        setPosition(order: 0, pattern: info?.orders.first ?? 0, row: 0)
    }

    /// Length of the song with its repeats and fade. If it loops forever, the
    /// length of one time through.
    var durationSeconds: Double {
        timeline?.durationSeconds(looping: looping) ?? info?.durationSeconds ?? 0
    }

    /// The audible position, exactly, on the same scale as `durationSeconds`.
    var currentSeconds: Double { songSeconds(player?.state.positionSeconds ?? 0) }

    func seek(toSeconds seconds: Double) {
        guard let player else {
            return
        }
        prepareToSeek()
        player.seek(toSeconds: seconds)
        elapsedSeconds = Int(seconds)
    }

    func seek(order: Int, row: Int = 0) {
        guard let player, let info, info.orders.indices.contains(order) else {
            return
        }
        prepareToSeek()
        player.seek(order: order, row: row)
        setPosition(order: order, pattern: info.orders[order], row: row)
    }

    func goToNextOrder() {
        guard let order = orderNavigation?.next(after: orderIndex) else {
            return
        }
        seek(order: order)
    }

    func goToPreviousOrder() {
        guard let order = orderNavigation?.previous(from: orderIndex, row: rowIndex) else {
            return
        }
        seek(order: order)
    }

    /// Call once per display frame to sync observable state with what is audible.
    func updatePlaybackState() {
        guard let player, let info else { return }
        let state = player.state
        playbackState = state

        setPosition(order: state.order, pattern: state.pattern, row: state.row)
        let seconds = Int(songSeconds(state.positionSeconds))
        if elapsedSeconds != seconds { elapsedSeconds = seconds }
        let newTempo = Int(state.tempo.rounded())
        if tempo != newTempo { tempo = newTempo }

        let useInstruments = !info.instrumentNames.isEmpty
        var instruments = lastInstrumentPerChannel
        var samplesNow: Set<Int> = []
        var instrumentsNow: Set<Int> = []
        for voice in state.voices where voice.isActive {
            if isPlaying {
                if let sample = voice.sample { samplesNow.insert(sample) }
                if let instrument = voice.instrument { instrumentsNow.insert(instrument) }
            }
            guard let ch = voice.channel, instruments.indices.contains(ch) else { continue }
            if let index = useInstruments ? voice.instrument : voice.sample {
                instruments[ch] = index
            }
        }
        if instruments != lastInstrumentPerChannel {
            lastInstrumentPerChannel = instruments
        }
        if activeSamples != samplesNow { activeSamples = samplesNow }
        if activeInstruments != instrumentsNow { activeInstruments = instrumentsNow }
    }
}

// MARK: - Private

private extension PlayerSession {
    var orderNavigation: OrderNavigation? {
        info.map { OrderNavigation(orders: $0.orders, patternCount: $0.numPatterns) }
    }

    func setPosition(order: Int, pattern: Int, row: Int) {
        if orderIndex != order { orderIndex = order }
        if patternIndex != pattern { patternIndex = pattern }
        if rowIndex != row { rowIndex = row }
    }

    func handle(_ event: PlaybackEvent) {
        switch event {
        case .paused, .stopped:
            stopEngineIfIdle()
        case .seeked(_, _, let seconds):
            pendingSeeks -= 1
            delegate?.playerSessionDidSeek(self, toSeconds: songSeconds(seconds))
            stopEngineIfIdle()
        case .ended:
            // The user may have paused while the last samples were playing.
            if isPlaying {
                delegate?.playerSessionDidFinishSong(self)
            }
        case .started, .resumed, .row, .subsongChanged:
            break
        }
    }

    /// Player commands only take effect while audio is being pulled, so a
    /// seek while paused needs the engine for a moment. `stopEngineIfIdle()`
    /// stops it again once the seek has happened.
    func prepareToSeek() {
        pendingSeeks += 1
        do {
            try audioEngine.start()
        } catch {
            Self.logger.error("Couldn't start audio to seek: \(error)")
        }
    }

    /// A running engine keeps the audio hardware on and the Mac awake.
    func stopEngineIfIdle() {
        if !isPlaying, pendingSeeks <= 0 {
            audioEngine.pause()
        }
    }

    func applyLooping() {
        player?.setLooping(looping)
    }

    /// The player counts up for as long as a song plays. One that loops
    /// forever has no total to count towards, so go around with it instead.
    func songSeconds(_ playedSeconds: Double) -> Double {
        guard looping == .forever, let timeline else {
            return playedSeconds
        }
        return timeline.secondsInFirstPass(at: playedSeconds)
    }

    func applyVolume() {
        // Squared, because loudness isn't linear in amplitude: this spreads
        // the audible change over the whole slider.
        audioEngine.volume = isMuted ? 0 : Float(volume * volume)
    }
}
