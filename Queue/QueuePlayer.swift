import AppKit
import Observation
import OpenMPTKit
import OSLog
import SwiftData

/// Plays the queue. Every control in the app (toolbar, menus, media keys, the
/// Dock menu) goes through here, and it decides what happens when a song ends.
@Observable
final class QueuePlayer {
    let session: PlayerSession
    let queue: PlayQueue

    /// The file that is loaded, whether or not it's still in the queue.
    private(set) var currentFile: TrackerFile?
    /// Files being read before they join the queue.
    private(set) var isAdding = false
    /// Queued files that couldn't be found the last time they were needed.
    private(set) var missingFiles: Set<String> = []
    private(set) var recentURLs: [URL] = []

    /// How songs that loop play, unless they have their own settings.
    var defaultLoopSettings: LoopSettings {
        didSet {
            saveDefaultLoopSettings()
            applyLooping()
        }
    }
    /// Whether the toolbar's loop settings are open.
    var isShowingLoopSettings = false

    /// Stereo separation in percent for songs that don't have their own.
    var defaultStereoSeparation: Int {
        didSet {
            defaults.set(defaultStereoSeparation, forKey: Self.defaultStereoSeparationKey)
            applyStereoSeparation()
        }
    }
    /// Whether songs are brought to about the same volume.
    var isLevelingVolume: Bool {
        didSet {
            defaults.set(isLevelingVolume, forKey: Self.isLevelingVolumeKey)
            applyGain()
            measureLoudness()
        }
    }
    /// Whether the toolbar's sound settings are open.
    var isShowingSoundSettings = false

    /// The most recent failure, for the UI to show. Set it to nil to dismiss.
    var error: AppError?

    /// Going back within this many seconds of the start goes to the previous
    /// song; later than that, it restarts this one.
    private static let restartThreshold = 3
    private static let defaultLoopSettingsKey = "defaultLoopSettings"
    private static let defaultStereoSeparationKey = "defaultStereoSeparation"
    private static let isLevelingVolumeKey = "isLevelingVolume"

    /// Measures the queue's songs, one at a time. Nil when there's nothing to do.
    @ObservationIgnored private(set) var loudnessTask: Task<Void, Never>?
    /// Files that couldn't be measured, so they aren't tried over and over.
    @ObservationIgnored private var unmeasurableFiles: Set<String> = []

    /// False in tests, which shouldn't touch the user's recent files.
    @ObservationIgnored private var isActivated = false
    /// Held because a `ModelContext` doesn't keep its container alive.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let library: TrackLibrary
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()

    init(container: ModelContainer, defaults: UserDefaults = .standard) throws {
        self.container = container
        let context = container.mainContext
        session = PlayerSession(defaults: defaults)
        queue = try PlayQueue(context: context, defaults: defaults)
        library = TrackLibrary(context: context)
        self.defaults = defaults
        defaultLoopSettings = defaults.data(forKey: Self.defaultLoopSettingsKey)
            .flatMap { try? JSONDecoder().decode(LoopSettings.self, from: $0) } ?? LoopSettings()
        defaultStereoSeparation = defaults.object(forKey: Self.defaultStereoSeparationKey) as? Int
            ?? StereoSeparation.standard
        isLevelingVolume = defaults.object(forKey: Self.isLevelingVolumeKey) as? Bool ?? true
        session.delegate = self
        applyLooping()
        applyStereoSeparation()
    }

    /// Connects to the rest of the system (media keys, recent files) and loads
    /// the song from last time, paused where it was.
    func activate() {
        isActivated = true
        recentURLs = NSDocumentController.shared.recentDocumentURLs
        nowPlaying.start { [weak self] command in
            self?.perform(command)
        }
        resumeLastSong()
    }

    var songTitle: String? {
        guard let info = session.info else {
            return nil
        }
        let moduleTitle = info.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = moduleTitle.isEmpty ? currentFile?.displayName : moduleTitle
        guard let title, session.subsongIndex > 0 else {
            return title
        }
        return String(localized: "\(title) – \(session.subsongs[session.subsongIndex].title)")
    }

    // MARK: - Adding files

    /// Adds modules (and folders of them) to the queue, at the end unless
    /// `index` says otherwise. If nothing is playing, plays the first one.
    func open(_ urls: [URL], at index: Int? = nil) async {
        guard !urls.isEmpty else {
            return
        }
        isAdding = true
        let result = await library.importFiles(at: urls)
        isAdding = false

        if result.failures.count == 1 {
            error = result.failures.first
        } else if result.failures.count > 1 {
            error = .severalFailed(names: result.failures.compactMap(\.fileName))
        }
        missingFiles.subtract(result.files.map(\.contentHash))

        let entries = queue.insert(result.files, at: index)
        guard let first = entries.first else {
            return
        }
        noteRecent(urls)
        queue.selection = Set(entries.map(\.id))
        if !session.isPlaying {
            play(first)
        }
        measureLoudness()
    }

    func clearRecentURLs() {
        NSDocumentController.shared.clearRecentDocuments(nil)
        recentURLs = []
    }

    func showInFinder(_ file: TrackerFile) {
        do {
            NSWorkspace.shared.activateFileViewerSelecting([try library.url(for: file)])
        } catch {
            report(error, for: file)
        }
    }

    // MARK: - Transport

    var canPlay: Bool { session.info != nil || !queue.entries.isEmpty }

    /// Plays `entry` from the beginning.
    func play(_ entry: PlaylistEntry) {
        if let error = load(entry) {
            self.error = error
            return
        }
        startPlaying()
    }

    func play() {
        if session.info != nil {
            startPlaying()
        } else if let entry = queue.current ?? queue.entries.first {
            play(entry)
        }
    }

    func pause() {
        session.pause()
        saveLastPosition()
        updateNowPlaying()
    }

    func togglePlayPause() {
        if session.isPlaying {
            pause()
        } else {
            play()
        }
    }

    func stop() {
        session.stop()
        saveLastPosition()
        updateNowPlaying()
    }

    /// Goes to the next song, keeping a paused player paused.
    func playNext() {
        advance(playing: session.isPlaying)
    }

    /// Restarts this song, or goes to the previous one if it only just started.
    func playPrevious() {
        let wasPlaying = session.isPlaying
        guard session.elapsedSeconds < Self.restartThreshold, let entry = queue.takeEntryBeforeCurrent() else {
            seek(toSeconds: 0)
            return
        }
        if let error = load(entry, isGoingBack: true) {
            self.error = error
        } else if wasPlaying {
            startPlaying()
        }
    }

    func seek(toSeconds seconds: Double) {
        session.seek(toSeconds: seconds)
        updateNowPlaying(elapsed: seconds)
    }

    /// Goes to the start of another piece of music in the loaded file.
    func selectSubsong(_ index: Int) {
        session.selectSubsong(index)
        applyLooping()
        updateNowPlaying(elapsed: 0)
    }

    func goToNextOrder() {
        session.goToNextOrder()
    }

    func goToPreviousOrder() {
        session.goToPreviousOrder()
    }

    func setRepeatMode(_ mode: RepeatMode) {
        queue.repeatMode = mode
        applyLooping()
    }

    // MARK: - Looping

    /// The loaded song's own loop settings, or nil if it uses the default.
    var songLoopSettings: LoopSettings? {
        get { currentFile?.loopSettings }
        set {
            guard let currentFile else {
                return
            }
            library.setLoopSettings(newValue, in: currentFile)
            applyLooping()
        }
    }

    /// How the loaded song plays with `settings`, or with the default if nil.
    /// The default is for songs that were written to loop; the rest have an
    /// ending, so they play once.
    func looping(for settings: LoopSettings?) -> Looping {
        if let settings {
            return settings.looping
        }
        return session.timeline?.isWrittenToLoop == true ? defaultLoopSettings.looping : .once
    }

    // MARK: - Sound

    /// The loaded song's own stereo separation, or nil if it uses the default.
    var songStereoSeparation: Int? {
        get { currentFile?.stereoSeparation }
        set {
            guard let currentFile else {
                return
            }
            library.setStereoSeparation(newValue, in: currentFile)
            applyStereoSeparation()
        }
    }

    /// Decibels the user has added to the loaded song.
    var songVolumeOffset: Int {
        get { currentFile?.volumeOffset ?? 0 }
        set {
            guard let currentFile else {
                return
            }
            library.setVolumeOffset(newValue == 0 ? nil : newValue, in: currentFile)
            applyGain()
        }
    }

    /// Remembers where this song is, to pick up from there next launch.
    func saveLastPosition() {
        guard let currentFile else {
            return
        }
        let position = TrackLibrary.Position(subsong: session.subsongIndex, order: session.orderIndex, row: session.rowIndex)
        library.setLastPosition(position, in: currentFile)
    }
}

// MARK: - PlayerSessionDelegate

extension QueuePlayer: PlayerSessionDelegate {
    func playerSessionDidFinishSong(_ session: PlayerSession) {
        if queue.repeatMode == .one {
            // Only a subsong with nowhere to loop to gets here.
            seek(toSeconds: 0)
        } else {
            advance(playing: true)
        }
    }

    func playerSessionDidSeek(_ session: PlayerSession, toSeconds seconds: Double) {
        updateNowPlaying(elapsed: seconds)
    }
}

// MARK: - Private

private extension QueuePlayer {
    static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "player")

    func noteRecent(_ urls: [URL]) {
        guard isActivated else {
            return
        }
        urls.forEach(NSDocumentController.shared.noteNewRecentDocumentURL)
        recentURLs = NSDocumentController.shared.recentDocumentURLs
    }

    func startPlaying() {
        do {
            try session.play()
        } catch {
            self.error = .audioUnavailable(underlying: error)
        }
        updateNowPlaying()
    }

    /// Moves on to the next song that loads, skipping any that don't. Stops if
    /// there isn't one.
    func advance(playing: Bool) {
        // Bounded, so a repeating queue of missing files doesn't go round forever.
        for _ in queue.entries {
            guard let entry = queue.entryAfterCurrent() else {
                break
            }
            if queue.isPassComplete {
                queue.startNewPass()
            }
            if let error = load(entry) {
                Self.logger.error("Skipped a song: \(error)")
                // Step past it.
                queue.setCurrent(entry)
                continue
            }
            if playing {
                startPlaying()
            }
            return
        }
        queue.startNewPass()
        stop()
    }

    /// Loads `entry`, stopped at the beginning. On failure, returns why and
    /// leaves the current song alone.
    func load(_ entry: PlaylistEntry, isGoingBack: Bool = false) -> AppError? {
        guard let file = entry.trackerFile else {
            return .missingFile(name: "")
        }
        do {
            try session.load(try library.url(for: file))
        } catch {
            return failure(error, for: file)
        }
        missingFiles.remove(file.contentHash)
        currentFile = file
        queue.setCurrent(entry, isGoingBack: isGoingBack)
        applyLooping()
        applyStereoSeparation()
        applyGain()
        measureLoudness()
        return nil
    }

    func report(_ error: any Error, for file: TrackerFile) {
        self.error = failure(error, for: file)
    }

    func failure(_ error: any Error, for file: TrackerFile) -> AppError {
        let appError: AppError
        if let error = error as? AppError {
            appError = error
        } else if (error as? CocoaError)?.isFileError == true {
            appError = .missingFile(name: file.displayName)
        } else {
            appError = .loadFailed(url: URL(filePath: file.displayName), underlying: error)
        }
        if case .missingFile = appError {
            missingFiles.insert(file.contentHash)
        }
        return appError
    }

    /// A file that's gone is not an error here; the queue just starts empty.
    func resumeLastSong() {
        guard session.info == nil, let entry = queue.current, let file = entry.trackerFile else {
            return
        }
        // Read before loading, which starts from the top.
        let position = library.lastPosition(in: file)
        guard load(entry) == nil else {
            return
        }
        guard let position else {
            return
        }
        if position.subsong > 0 {
            selectSubsong(position.subsong)
        }
        if position.order != session.orderIndex || position.row != session.rowIndex {
            session.seek(order: position.order, row: position.row)
        }
    }

    /// Repeating one song goes around from its loop point, so it's seamless.
    /// It wins over the loop settings.
    func applyLooping() {
        session.looping = queue.repeatMode == .one ? .forever : looping(for: songLoopSettings)
        updateNowPlaying()
    }

    func applyStereoSeparation() {
        session.stereoSeparation = songStereoSeparation ?? defaultStereoSeparation
    }

    func applyGain() {
        let leveling = isLevelingVolume ? currentFile?.loudness?.levelingGain ?? 0 : 0
        session.gain = leveling + Double(songVolumeOffset)
    }

    /// Measures every song in the queue that hasn't been, the loaded one first.
    /// Doing them ahead of time means a song doesn't change volume after it
    /// starts. Each file is only ever measured once.
    func measureLoudness() {
        guard isLevelingVolume, loudnessTask == nil else {
            return
        }
        loudnessTask = Task(priority: .utility) {
            while isLevelingVolume, let file = nextUnmeasuredFile {
                do {
                    let loudness = try await Loudness.measure(try library.url(for: file))
                    library.setLoudness(loudness, in: file)
                    if file === currentFile {
                        applyGain()
                    }
                } catch {
                    Self.logger.error("Couldn't measure a song: \(error)")
                    unmeasurableFiles.insert(file.contentHash)
                }
            }
            loudnessTask = nil
        }
    }

    var nextUnmeasuredFile: TrackerFile? {
        func isUnmeasured(_ file: TrackerFile) -> Bool {
            file.loudness == nil && !unmeasurableFiles.contains(file.contentHash)
        }
        if let currentFile, isUnmeasured(currentFile) {
            return currentFile
        }
        return queue.entries.lazy.compactMap(\.trackerFile).first(where: isUnmeasured)
    }

    func saveDefaultLoopSettings() {
        do {
            defaults.set(try JSONEncoder().encode(defaultLoopSettings), forKey: Self.defaultLoopSettingsKey)
        } catch {
            Self.logger.error("Couldn't save the default loop settings: \(error)")
        }
    }

    func perform(_ command: NowPlayingCenter.Command) {
        switch command {
        case .play: play()
        case .pause: pause()
        case .togglePlayPause: togglePlayPause()
        case .next: playNext()
        case .previous: playPrevious()
        case .seek(let seconds): seek(toSeconds: seconds)
        }
    }

    func updateNowPlaying(elapsed: Double? = nil) {
        guard let info = session.info, let songTitle else {
            return
        }
        nowPlaying.update(
            title: songTitle,
            artist: info.artist,
            duration: session.durationSeconds,
            elapsed: elapsed ?? session.currentSeconds,
            isPlaying: session.isPlaying
        )
    }
}
