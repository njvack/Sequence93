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

    /// The most recent failure, for the UI to show. Set it to nil to dismiss.
    var error: AppError?

    /// Going back within this many seconds of the start goes to the previous
    /// song; later than that, it restarts this one.
    private static let restartThreshold = 3

    /// False in tests, which shouldn't touch the user's recent files.
    @ObservationIgnored private var isActivated = false
    /// Held because a `ModelContext` doesn't keep its container alive.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let library: TrackLibrary
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()

    init(container: ModelContainer, defaults: UserDefaults = .standard) throws {
        self.container = container
        let context = container.mainContext
        session = PlayerSession(defaults: defaults)
        queue = try PlayQueue(context: context, defaults: defaults)
        library = TrackLibrary(context: context)
        session.delegate = self
        applyRepeatMode()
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
        let title = info.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? currentFile?.displayName : title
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

    func goToNextOrder() {
        session.goToNextOrder()
    }

    func goToPreviousOrder() {
        session.goToPreviousOrder()
    }

    func setRepeatMode(_ mode: RepeatMode) {
        queue.repeatMode = mode
        applyRepeatMode()
    }

    /// Remembers where this song is, to pick up from there next launch.
    func saveLastPosition() {
        guard let currentFile else {
            return
        }
        let position = TrackLibrary.Position(order: session.orderIndex, row: session.rowIndex)
        library.setLastPosition(position, in: currentFile)
    }
}

// MARK: - PlayerSessionDelegate

extension QueuePlayer: PlayerSessionDelegate {
    func playerSessionDidFinishSong(_ session: PlayerSession) {
        advance(playing: true)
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
        updateNowPlaying()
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
        if let position, position.order > 0 || position.row > 0 {
            session.seek(order: position.order, row: position.row)
        }
    }

    /// Repeating one song is libopenmpt's own loop, so it's seamless and
    /// follows the song's loop point.
    func applyRepeatMode() {
        session.isLooping = queue.repeatMode == .one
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
            duration: info.durationSeconds,
            elapsed: elapsed ?? session.currentSeconds,
            isPlaying: session.isPlaying
        )
    }
}
