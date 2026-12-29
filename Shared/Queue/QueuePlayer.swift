import Foundation
import Observation
import OpenMPTKit
import OSLog
import SwiftData

/// Where each platform's app does its part.
protocol QueuePlayerDelegate: AnyObject {
    /// The user added these files and folders.
    func queuePlayer(_ player: QueuePlayer, didAdd urls: [URL])
    /// Whether `queuePlayerPrepareToPlay` has to finish before there's sound.
    func queuePlayerNeedsPreparation(_ player: QueuePlayer) -> Bool
    /// Throw if there can't be any sound now.
    func queuePlayerPrepareToPlay(_ player: QueuePlayer) async throws
}

/// Plays the queue and the playlists. Every control in the app (toolbar, menus,
/// media keys, the Dock menu) goes through here, and it decides what happens
/// when a song ends.
@Observable
final class QueuePlayer {
    let session: PlayerSession
    let playlists: PlaylistStore
    let order: PlayOrder
    /// Finds songs' files. Import through this class instead.
    let library: TrackLibrary
    /// The questions the playlist commands ask.
    let playlistPrompts = PlaylistPrompts()

    /// The file that is loaded, whether or not it's still in a list.
    private(set) var currentFile: TrackerFile?
    /// Whether files are being read before they join a list.
    private(set) var isAdding = false
    /// Files that couldn't be found the last time they were needed.
    private(set) var missingFiles: Set<String> = []
    /// The song that plays as soon as it has been downloaded.
    private(set) var awaitedID: SongEntry.ID?

    /// How songs that loop play, unless they have their own settings.
    var defaultLoopSettings: LoopSettings {
        didSet {
            saveDefaultLoopSettings()
            applyLooping()
        }
    }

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
    /// Whether the toolbar's song settings are open.
    var isShowingSongSettings = false

    /// The most recent failure, for the UI to show. Set it to nil to dismiss.
    var error: AppError?

    /// Going back within this many seconds of the start goes to the previous
    /// song; later than that, it restarts this one.
    private static let restartThreshold = 3
    /// How many seconds to wait for a song's download.
    private static let downloadTimeout = 60
    private static let defaultLoopSettingsKey = "defaultLoopSettings"
    private static let defaultStereoSeparationKey = "defaultStereoSeparation"
    private static let isLevelingVolumeKey = "isLevelingVolume"

    /// Measures the songs in the lists, one at a time. Nil when there's nothing to do.
    @ObservationIgnored private(set) var loudnessTask: Task<Void, Never>?
    /// Files that couldn't be measured, so they aren't tried over and over.
    @ObservationIgnored private var unmeasurableFiles: Set<String> = []

    @ObservationIgnored private var downloadTask: Task<Void, Never>?
    /// Starts playing once the delegate is ready for it.
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private let playlistSync: PlaylistSync
    @ObservationIgnored private let settingsSync: SettingsSync
    /// Writes changed settings after a moment, because dragging a slider changes
    /// them many times.
    @ObservationIgnored private var settingsTask: Task<Void, Never>?
    @ObservationIgnored private var isRefreshingFolder = false
    @ObservationIgnored private var needsFolderRefresh = false
    /// Waits for a pause in the edits before writing them to the folder.
    @ObservationIgnored private var playlistChangeTask: Task<Void, Never>?

    @ObservationIgnored weak var delegate: (any QueuePlayerDelegate)?
    /// Held because a `ModelContext` doesn't keep its container alive.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()

    init(
        container: ModelContainer,
        defaults: UserDefaults = .standard,
        deviceName: String = "Device",
        folderIndexURL: URL = .applicationSupportDirectory.appending(path: "folder-index.json"),
        playlistStateURL: URL = .applicationSupportDirectory.appending(path: "folder-playlists.json")
    ) throws {
        self.container = container
        let context = container.mainContext
        session = PlayerSession(defaults: defaults)
        playlists = try PlaylistStore(context: context, defaults: defaults)
        order = PlayOrder(playlists: playlists, defaults: defaults)
        library = TrackLibrary(context: context, defaults: defaults, folderIndexURL: folderIndexURL)
        playlistSync = PlaylistSync(playlists: playlists, library: library, stateURL: playlistStateURL)
        settingsSync = SettingsSync(library: library, defaults: defaults, deviceName: deviceName)
        self.defaults = defaults
        defaultLoopSettings = defaults.data(forKey: Self.defaultLoopSettingsKey)
            .flatMap { try? JSONDecoder().decode(LoopSettings.self, from: $0) } ?? LoopSettings()
        defaultStereoSeparation = defaults.object(forKey: Self.defaultStereoSeparationKey) as? Int
            ?? StereoSeparation.standard
        isLevelingVolume = defaults.object(forKey: Self.isLevelingVolumeKey) as? Bool ?? true
        session.delegate = self
        playlists.delegate = self
        applyLooping()
        applyStereoSeparation()
    }

    /// Connects to the rest of the system (media keys) and loads
    /// the song from last time, paused where it was.
    func activate() {
        nowPlaying.start { [weak self] command in
            self?.perform(command)
        }
        library.openFolder()
        resumeLastSong()
        Task { await refreshFolder() }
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

    /// Opens modules (and folders of them): adds them to the end of the queue
    /// and shows it. If nothing is playing, plays the first one.
    func open(_ urls: [URL]) async {
        guard !urls.isEmpty else {
            return
        }
        playlists.shown = playlists.queue
        await add(urls, to: playlists.queue)
    }

    /// Adds modules (and folders of them) to `list`, at the end unless `index`
    /// says otherwise. Adding to the queue starts it if nothing is playing.
    func add(_ urls: [URL], to list: SongList, at index: Int? = nil) async {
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

        // The playlist may have been deleted while the files were read.
        guard playlists.list(withID: list.id) != nil else {
            return
        }
        let entries = list.insert(result.files, at: index)
        guard let first = entries.first else {
            return
        }
        delegate?.queuePlayer(self, didAdd: urls)
        list.selection = Set(entries.map(\.id))
        if list.isQueue, !isPlayingOrStarting {
            play(first, in: list)
        }
        measureLoudness()
    }

    /// Shows that something went wrong with `file`.
    func report(_ error: any Error, for file: TrackerFile) {
        self.error = failure(error, for: file)
    }

    // MARK: - The library folder

    /// Whether songs are copied into the folder.
    var isCopyingSongs: Bool {
        get { library.keepsCopies }
        set {
            library.keepsCopies = newValue
            if newValue {
                Task { await refreshFolder() }
            }
        }
    }

    func useFolder(_ url: URL) async {
        do {
            try library.setFolder(url)
        } catch {
            self.error = .folderNotUsable(url: url, underlying: error)
            return
        }
        playlistSync.forget()
        await refreshFolder()
    }

    /// Catches up with changes made to the folder in Finder or on other
    /// devices, then copies in songs from the lists that aren't there yet, and
    /// writes playlists that have changed.
    func refreshFolder() async {
        needsFolderRefresh = true
        guard !isRefreshingFolder else {
            return
        }
        isRefreshingFolder = true
        while needsFolderRefresh {
            needsFolderRefresh = false
            library.openFolder()
            await library.scanFolder()
            guard let folder = library.folder else {
                continue
            }
            missingFiles = missingFiles.filter { !folder.hasSong($0) && !folder.isAwaitingDownload($0) }
            if library.keepsCopies {
                let missing = await library.copyToFolder(playlists.all.flatMap(\.files))
                missingFiles.formUnion(missing.map(\.contentHash))
            }
            await syncSettings()
            let reordered = await playlistSync.sync()
            if !reordered.isEmpty {
                error = .playlistsReordered(names: reordered)
            }
        }
        isRefreshingFolder = false
    }

    /// Moves the copies the app has made to the Trash. Returns how many had to
    /// be kept, or nil if it didn't finish.
    func clearCopies() async -> Int? {
        do {
            return try await library.clearCopies()
        } catch {
            if let folder = library.folder {
                self.error = .folderNotUsable(url: folder.root, underlying: error)
            }
            return nil
        }
    }

    // MARK: - Playlists

    /// Does what the naming prompt was for.
    func finishNaming() {
        let name = playlistPrompts.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            return
        }
        switch playlistPrompts.naming {
        case .rename(let list):
            playlists.rename(list, to: name)
        case .create(let files):
            do {
                try playlists.create(named: name, files: files)
            } catch {
                self.error = .playlistNotCreated(name: name, underlying: error)
            }
        }
    }

    /// Writes `list` as an M3U file that other players can open.
    func export(_ list: SongList, to url: URL) {
        var songs: [M3UPlaylist.Song] = []
        var missing: [String] = []
        for entry in list.entries {
            guard let file = entry.trackerFile, let fileURL = try? library.url(for: file) else {
                missing.append(entry.trackerFile?.displayName ?? "")
                continue
            }
            songs.append(M3UPlaylist.Song(title: file.moduleTitle ?? file.displayName, url: fileURL))
        }
        do {
            try Data(M3UPlaylist.text(for: songs).utf8).write(to: url)
        } catch {
            self.error = .exportFailed(name: list.title, underlying: error)
            return
        }
        if !missing.isEmpty {
            error = .exportIncomplete(names: missing)
        }
    }

    // MARK: - Transport

    var canPlay: Bool { session.info != nil || order.current != nil || !playlists.shown.entries.isEmpty }

    /// Plays `entry` from the beginning, and carries on through `list`. If it
    /// hasn't been downloaded, plays it when it has.
    func play(_ entry: SongEntry, in list: SongList) {
        switch load(entry, in: list) {
        case nil:
            startPlaying()
        case .notDownloaded(let name):
            playWhenDownloaded(entry, in: list) {
                self.error = .notDownloaded(name: name)
            }
        case let error:
            self.error = error
        }
    }

    func play() {
        if session.info != nil {
            startPlaying()
        } else if let entry = order.current {
            play(entry, in: order.list)
        } else {
            play(playlists.shown)
        }
    }

    /// Plays `list` from the top, or from anywhere if shuffled.
    func play(_ list: SongList) {
        guard let entry = order.isShuffled ? list.entries.randomElement() : list.entries.first else {
            return
        }
        play(entry, in: list)
    }

    func pause() {
        stopWaiting()
        session.pause()
        saveLastPosition()
        updateNowPlaying()
    }

    func togglePlayPause() {
        if isPlayingOrStarting {
            pause()
        } else {
            play()
        }
    }

    func stop() {
        stopWaiting()
        session.stop()
        saveLastPosition()
        updateNowPlaying()
    }

    /// Goes to the next song, keeping a paused player paused.
    func playNext() {
        advance(playing: isPlayingOrStarting)
    }

    /// Restarts this song, or goes to the previous one if it only just started.
    func playPrevious() {
        let wasPlaying = isPlayingOrStarting
        stopWaiting()
        guard session.elapsedSeconds < Self.restartThreshold, let entry = order.takeEntryBeforeCurrent() else {
            seek(toSeconds: 0)
            return
        }
        if let error = load(entry, in: order.list, isGoingBack: true) {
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
        order.repeatMode = mode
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
            syncSettingsSoon()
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
            syncSettingsSoon()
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
            syncSettingsSoon()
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

// MARK: - PlaylistStoreDelegate

extension QueuePlayer: PlaylistStoreDelegate {
    func playlistStoreDidChange(_ store: PlaylistStore) {
        guard library.folder != nil else {
            return
        }
        // Edits come in bursts, and each refresh looks through the whole folder.
        playlistChangeTask?.cancel()
        playlistChangeTask = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled {
                // On its own, so that another edit doesn't cancel it halfway.
                Task { await refreshFolder() }
            }
        }
    }

    func playlistStore(_ store: PlaylistStore, didDelete list: SongList) {
        playlistSync.noteDeletion(of: list.id)
        playlistStoreDidChange(store)
    }
}

// MARK: - PlayerSessionDelegate

extension QueuePlayer: PlayerSessionDelegate {
    func playerSessionDidFinishSong(_ session: PlayerSession) {
        guard awaitedID == nil else {
            // The user has picked what comes next, and it's on its way.
            session.stop()
            return
        }
        if order.repeatMode == .one {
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

    /// Whether a song is playing, or is about to.
    var isPlayingOrStarting: Bool { session.isPlaying || startTask != nil }

    /// Forgets about a song that was going to play once it could.
    func stopWaiting() {
        startTask?.cancel()
        startTask = nil
        downloadTask?.cancel()
        downloadTask = nil
        awaitedID = nil
    }

    /// Calls `onTimeout` if it takes too long.
    func playWhenDownloaded(_ entry: SongEntry, in list: SongList, onTimeout: @escaping () -> Void) {
        stopWaiting()
        awaitedID = entry.id
        downloadTask = Task {
            for _ in 0..<Self.downloadTimeout {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                switch load(entry, in: list) {
                case nil:
                    startPlaying()
                    return
                case .notDownloaded:
                    continue
                case let error:
                    stopWaiting()
                    self.error = error
                    return
                }
            }
            stopWaiting()
            onTimeout()
        }
    }

    func startPlaying() {
        stopWaiting()
        guard let delegate, delegate.queuePlayerNeedsPreparation(self) else {
            startSession()
            return
        }
        startTask = Task {
            do {
                try await delegate.queuePlayerPrepareToPlay(self)
            } catch {
                if !Task.isCancelled {
                    startTask = nil
                    self.error = .audioUnavailable(underlying: error)
                }
                return
            }
            if !Task.isCancelled {
                startTask = nil
                startSession()
            }
        }
    }

    func startSession() {
        do {
            try session.play()
        } catch {
            self.error = .audioUnavailable(underlying: error)
        }
        updateNowPlaying()
    }

    /// Moves on to the next song that loads, skipping any that don't. Stops if
    /// there isn't one. If it's playing, waits for a song that hasn't been
    /// downloaded, unless `waits` is false.
    func advance(playing: Bool, waits: Bool = true) {
        stopWaiting()
        // Bounded, so a repeating list of missing files doesn't go round forever.
        for _ in order.list.entries {
            guard let entry = order.entryAfterCurrent() else {
                break
            }
            if order.isPassComplete {
                order.startNewPass()
            }
            if let error = load(entry, in: order.list) {
                if case .notDownloaded = error, playing, waits {
                    let list = order.list
                    session.pause()
                    playWhenDownloaded(entry, in: list) {
                        // We may be offline, so go on with songs that are here.
                        self.order.setCurrent(entry, in: list)
                        self.advance(playing: true, waits: false)
                    }
                    return
                }
                Self.logger.error("Skipped a song: \(error)")
                // Step past it.
                order.setCurrent(entry, in: order.list)
                continue
            }
            if playing {
                startPlaying()
            }
            return
        }
        order.startNewPass()
        stop()
    }

    /// Loads `entry`, stopped at the beginning. On failure, returns why and
    /// leaves the current song alone.
    func load(_ entry: SongEntry, in list: SongList, isGoingBack: Bool = false) -> AppError? {
        guard let file = entry.trackerFile else {
            return .missingFile(name: "")
        }
        do {
            try session.load(try library.data(for: file, downloads: true))
        } catch {
            return failure(error, for: file)
        }
        missingFiles.remove(file.contentHash)
        // It may only have been waiting for its download.
        unmeasurableFiles.remove(file.contentHash)
        currentFile = file
        order.setCurrent(entry, in: list, isGoingBack: isGoingBack)
        applyLooping()
        applyStereoSeparation()
        applyGain()
        measureLoudness()
        // A random pick would be a different one when it's time to play it.
        if !order.isShuffled, let next = order.entryAfterCurrent()?.trackerFile {
            library.startDownload(of: next)
        }
        return nil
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

    /// A file that's gone is not an error here; nothing is loaded then.
    func resumeLastSong() {
        guard session.info == nil, let entry = order.current, let file = entry.trackerFile else {
            return
        }
        // Read before loading, which starts from the top.
        let position = library.lastPosition(in: file)
        guard load(entry, in: order.list) == nil else {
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
        session.looping = order.repeatMode == .one ? .forever : looping(for: songLoopSettings)
        updateNowPlaying()
    }

    func applyStereoSeparation() {
        session.stereoSeparation = songStereoSeparation ?? defaultStereoSeparation
    }

    func applyGain() {
        let leveling = isLevelingVolume ? currentFile?.loudness?.levelingGain ?? 0 : 0
        session.gain = leveling + Double(songVolumeOffset)
    }

    /// Measures songs that haven't been: the loaded one first, then the rest of
    /// the list that's playing, then the queue. Not the other playlists, because
    /// measuring means playing the whole song and there can be thousands.
    /// Doing them ahead of time means a song doesn't change volume after it
    /// starts. Each file is only ever measured once.
    func measureLoudness() {
        guard isLevelingVolume, loudnessTask == nil else {
            return
        }
        loudnessTask = Task(priority: .utility) {
            while isLevelingVolume, let file = nextUnmeasuredFile {
                do {
                    let loudness = try await Loudness.measure(try library.data(for: file, downloads: false))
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
        return [order.list, playlists.queue].lazy
            .flatMap(\.entries)
            .compactMap(\.trackerFile)
            .first(where: isUnmeasured)
    }

    func syncSettings() async {
        await settingsSync.sync()
        // The loaded song's may have come from another device.
        applyLooping()
        applyStereoSeparation()
        applyGain()
    }

    func syncSettingsSoon() {
        settingsTask?.cancel()
        settingsTask = Task {
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            await refreshFolder()
        }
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
