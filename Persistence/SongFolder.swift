import AppKit
import Observation
import OSLog

/// A folder the user picks, where the library keeps songs as ordinary files.
/// It can be in iCloud Drive or anything else that syncs, so files may be moved,
/// added or removed at any time, by other devices too. Songs are found by their
/// content, wherever they are in it. See docs/library-folder.md.
@Observable
final class SongFolder {
    /// A module in the folder, as it was when it was last read.
    nonisolated struct Song: Codable, Hashable, Sendable {
        /// Relative to the folder.
        let path: String
        let contentHash: String
        let size: Int
        let modified: Date
    }

    /// Where the app puts the songs it copies.
    nonisolated static let songsFolderName = "Songs"

    let root: URL
    private(set) var songs: [Song] {
        didSet { pathsByHash = Self.pathsByHash(songs) }
    }
    /// Files that haven't been downloaded to this Mac, so we don't know yet
    /// which songs they are.
    private(set) var pendingCount = 0
    /// False while the folder can't be read, such as when its disk is ejected.
    private(set) var isReachable = true

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "folder")
    private var pathsByHash: [String: String]
    /// Remembers what's in each file, so that only new and changed ones have to
    /// be read. It's only a cache; without it, everything is read again.
    @ObservationIgnored private let indexURL: URL
    @ObservationIgnored private let isScoped: Bool
    @ObservationIgnored private var hasScanned = false
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var addedDuringScan: [Song] = []
    /// Content hashes of songs that are being written.
    @ObservationIgnored private var adding: Set<String> = []

    init(root: URL, indexURL: URL) {
        // For as long as this exists, because songs are read at any time.
        isScoped = root.startAccessingSecurityScopedResource()
        self.root = root
        self.indexURL = indexURL
        let index = (try? Data(contentsOf: indexURL)).flatMap { try? JSONDecoder().decode(Index.self, from: $0) }
        let songs = index?.root == root.path ? index?.songs ?? [] : []
        self.songs = songs
        pathsByHash = Self.pathsByHash(songs)
    }

    deinit {
        if isScoped {
            root.stopAccessingSecurityScopedResource()
        }
    }

    /// Bytes in all the songs.
    var size: Int { songs.reduce(0) { $0 + $1.size } }

    func hasSong(_ contentHash: String) -> Bool {
        pathsByHash[contentHash] != nil
    }

    /// Where the song is, if it's still there.
    func url(for contentHash: String) -> URL? {
        guard let path = pathsByHash[contentHash] else {
            return nil
        }
        let url = root.appending(path: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The song's data, or nil if it isn't here any more. Throws rather than
    /// waits if it has to be downloaded first.
    func data(for contentHash: String) throws -> Data? {
        guard let url = url(for: contentHash) else {
            return nil
        }
        guard FolderScan.isDownloaded(url) else {
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
            throw AppError.notDownloaded(name: url.lastPathComponent)
        }
        let data = try Data(contentsOf: url)
        return ModuleFileContents.hash(data) == contentHash ? data : nil
    }

    func contains(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path + "/")
    }

    /// Finds out what's in the folder now. If a scan is going, waits for that.
    func scan() async {
        if let scanTask {
            await scanTask.value
            return
        }
        let task = Task {
            addedDuringScan = []
            do {
                let known = Dictionary(songs.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
                let scan = try await FolderScan.scan(root, known: known)
                let added = Set(addedDuringScan.map(\.path))
                let found = scan.songs.filter { !added.contains($0.path) } + addedDuringScan
                if found != songs {
                    songs = found
                }
                pendingCount = scan.pendingCount
                isReachable = true
                hasScanned = true
                saveIndex()
            } catch {
                // Keep what we knew. It may only be a disk that's ejected.
                Self.logger.error("Couldn't read the folder: \(error)")
                isReachable = false
            }
            scanTask = nil
        }
        scanTask = task
        await task.value
    }

    /// Writes a song into the folder, unless it's in there already. Returns
    /// false if it has to wait: until everything has been downloaded, there's no
    /// telling whether it's there. Call `saveIndex()` after adding some.
    @discardableResult
    func add(_ data: Data, contentHash: String, name: String) async throws -> Bool {
        if !hasScanned {
            await scan()
        }
        if hasSong(contentHash) {
            return true
        }
        guard isReachable, pendingCount == 0, adding.insert(contentHash).inserted else {
            return false
        }
        defer { adding.remove(contentHash) }
        include(try await FolderScan.write(data, contentHash: contentHash, name: name, in: root))
        return true
    }

    /// Takes note of a song that's already in the folder.
    func note(_ url: URL, contentHash: String) throws {
        let path = String(url.resolvingSymlinksInPath().path.dropFirst(root.resolvingSymlinksInPath().path.count + 1))
        include(try FolderScan.song(at: path, in: root, contentHash: contentHash))
    }

    /// Moves the copies of a song that the app would have made to the Trash,
    /// leaving any the user has put elsewhere in the folder.
    func trashCopies(of contentHash: String) throws {
        for song in songs where song.contentHash == contentHash && Self.isInSongsFolder(song) {
            try FileManager.default.trashItem(at: root.appending(path: song.path), resultingItemURL: nil)
            songs.removeAll { $0.path == song.path }
        }
    }

    /// Songs in the subfolder that the app copies to.
    var copies: [Song] { songs.filter(Self.isInSongsFolder) }

    func saveIndex() {
        do {
            try FileManager.default.createDirectory(at: indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Index(root: root.path, songs: songs)).write(to: indexURL, options: .atomic)
        } catch {
            Self.logger.error("Couldn't save the folder's index: \(error)")
        }
    }

    /// Runs a modal open panel for a folder. Returns nil if cancelled.
    static func chooseWithOpenPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = String(localized: "Choose a folder for your songs. One in iCloud Drive is shared with your other devices.")
        guard panel.runModal() == .OK else {
            return nil
        }
        return panel.url
    }
}

// MARK: - Private

private extension SongFolder {
    nonisolated struct Index: Codable {
        let root: String
        let songs: [Song]
    }

    static func pathsByHash(_ songs: [Song]) -> [String: String] {
        Dictionary(songs.map { ($0.contentHash, $0.path) }, uniquingKeysWith: { first, _ in first })
    }

    static func isInSongsFolder(_ song: Song) -> Bool {
        song.path.hasPrefix(songsFolderName + "/")
    }

    func include(_ song: Song) {
        songs.removeAll { $0.path == song.path }
        songs.append(song)
        addedDuringScan.append(song)
    }
}
