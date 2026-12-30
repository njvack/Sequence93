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
    /// The pieces of music in the loaded module. Most have one.
    private(set) var subsongs: [Subsong] = []
    /// Index of the subsong that's playing. The "song" everywhere else here.
    private(set) var subsongIndex = 0
    /// Every row of the song in the order it plays, and where it loops.
    private(set) var timeline: SongTimeline?
    private var orderNavigation = OrderNavigation(rows: [])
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

    /// Percent of the song's own stereo width: 0 is mono, 100 is as written.
    var stereoSeparation = 100 {
        didSet {
            // `play()` applies it too. Commands pile up while no audio is being
            // pulled, so a paused player doesn't get one per slider step.
            if isPlaying, stereoSeparation != oldValue { applyStereoSeparation() }
        }
    }

    /// Decibels added to the song, separately from the user's volume.
    var gain = 0.0 {
        didSet {
            // Like `stereoSeparation`, `play()` applies it too.
            if isPlaying, gain != oldValue { applyGain() }
        }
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
    /// Seeks and changes of subsong sent to the player that haven't been heard yet.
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
    func load(_ data: Data) throws {
        let newPlayer = try Player(data: data)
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
        subsongs = newPlayer.info.subsongNames.enumerated().map { index, name in
            Subsong(
                index: index,
                name: name,
                durationSeconds: newPlayer.info.timeline(subsong: index)?.durationSeconds
            )
        }
        isPlaying = false
        showStart(ofSubsong: 0, in: newPlayer.info)
        tempo = Int(newPlayer.state.tempo.rounded())
    }

    /// Goes to the start of a subsong, and keeps playing if it was playing.
    func selectSubsong(_ index: Int) {
        guard let player, let info, subsongs.indices.contains(index) else {
            return
        }
        prepareToSeek()
        player.selectSubsong(index)
        showStart(ofSubsong: index, in: info)
    }

    /// Plays from the current position. Throws if audio output can't start.
    func play() throws {
        guard let player else {
            return
        }
        try audioEngine.start()
        applyStereoSeparation()
        applyGain()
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
        showFirstRow()
    }

    /// Call when the sound moves to another speaker, so that what's on screen
    /// stays in step with what's heard.
    func updateOutputLatency() {
        audioEngine.updatePresentationLatency()
    }

    /// Length of the song with its repeats and fade. If it loops forever, the
    /// length of one time through.
    var durationSeconds: Double {
        timeline?.durationSeconds(looping: looping) ?? info?.durationSeconds ?? 0
    }

    /// The audible position, exactly, on the same scale as `durationSeconds`.
    var currentSeconds: Double { songSeconds(player?.state.positionSeconds ?? 0) }

    /// What is audible right now, read from the player. For views that can be
    /// open when nothing is calling `updatePlaybackState()`.
    var audibleState: PlaybackState? { player?.state }

    func seek(toSeconds seconds: Double) {
        guard let player else {
            return
        }
        prepareToSeek()
        player.seek(toSeconds: seconds)
        elapsedSeconds = Int(seconds)
    }

    /// Does nothing if the song never plays that row.
    func seek(order: Int, row: Int) {
        guard let player, let target = timeline?.rows.first(where: { $0.order == order && $0.row == row }) else {
            return
        }
        prepareToSeek()
        player.seek(order: order, row: row)
        setPosition(order: order, pattern: target.pattern, row: row)
    }

    /// The last order the song plays.
    var lastOrder: Int { orderNavigation.starts.last?.order ?? 0 }

    func goToNextOrder() {
        guard let start = orderNavigation.next(after: orderIndex) else {
            return
        }
        seek(order: start.order, row: start.row)
    }

    func goToPreviousOrder() {
        guard let start = orderNavigation.previous(from: orderIndex, row: rowIndex) else {
            return
        }
        seek(order: start.order, row: start.row)
    }

    /// Call once per display frame to sync observable state with what is audible.
    func updatePlaybackState() {
        guard let player, let info else { return }
        let state = player.state
        // Just after a change of subsong, the old one is still audible.
        guard state.subsong == subsongIndex else {
            return
        }
        playbackState = state

        // Until a seek is heard, `state` is from before it. Keep showing where
        // the seek is going instead of jumping back.
        if pendingSeeks <= 0 {
            setPosition(order: state.order, pattern: state.pattern, row: state.row)
            let seconds = Int(songSeconds(state.positionSeconds))
            if elapsedSeconds != seconds { elapsedSeconds = seconds }
        }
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
    func showStart(ofSubsong index: Int, in info: ModuleInfo) {
        subsongIndex = index
        timeline = info.timeline(subsong: index)
        orderNavigation = OrderNavigation(rows: timeline?.rows ?? [])
        playbackState = nil
        showFirstRow()
        elapsedSeconds = 0
        lastInstrumentPerChannel = Array(repeating: nil, count: info.numChannels)
        activeSamples = []
        activeInstruments = []
    }

    func showFirstRow() {
        let first = timeline?.rows.first
        setPosition(order: first?.order ?? 0, pattern: first?.pattern ?? 0, row: first?.row ?? 0)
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
        case .subsongChanged:
            pendingSeeks -= 1
            delegate?.playerSessionDidSeek(self, toSeconds: 0)
            stopEngineIfIdle()
        case .ended:
            // The user may have paused while the last samples were playing.
            if isPlaying {
                delegate?.playerSessionDidFinishSong(self)
            }
        case .started, .resumed, .row:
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

    func applyStereoSeparation() {
        player?.setRenderParameter(.stereoSeparation(percent: Int32(stereoSeparation)))
    }

    func applyGain() {
        player?.setRenderParameter(.masterGain(millibel: Int32((gain * 100).rounded())))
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
