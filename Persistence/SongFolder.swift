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
    /// Files that haven't been downloaded to this Mac, so we don't know which
    /// songs they are.
    private(set) var unidentified: [Song] = []
    /// False while the folder can't be read, such as when its disk is ejected.
    private(set) var isReachable = true

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "folder")
    /// Changed one by one while songs are copied in, because rebuilding them
    /// each time would be slow with thousands of songs.
    private var songsByPath: [String: Song]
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
        let songs = index?.version == Index.currentVersion && index?.root == Self.indexedPath(of: root) ? index?.songs ?? [] : []
        songsByPath = Self.songsByPath(songs)
        pathsByHash = Self.pathsByHash(songs)
    }

    deinit {
        if isScoped {
            root.stopAccessingSecurityScopedResource()
        }
    }

    var songCount: Int { songsByPath.count }

    /// Bytes in all the songs.
    var size: Int { songsByPath.values.reduce(0) { $0 + $1.size } }

    func hasSong(_ contentHash: String) -> Bool {
        pathsByHash[contentHash] != nil
    }

    /// Where the song is, relative to the folder.
    func path(for contentHash: String) -> String? { pathsByHash[contentHash] }

    func contentHash(at path: String) -> String? { songsByPath[path]?.contentHash }

    /// Where the song is, if it's still there.
    func url(for contentHash: String) -> URL? {
        guard let path = pathsByHash[contentHash] else {
            return nil
        }
        let url = root.appending(path: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The song's data, or nil if it isn't here any more. If it's not on this
    /// Mac, throws rather than waits, after asking for it if `downloads` is true.
    func data(for contentHash: String, downloads: Bool) throws -> Data? {
        guard let url = url(for: contentHash) else {
            return nil
        }
        guard FolderScan.isDownloaded(url) else {
            if downloads {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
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
                let scan = try await FolderScan.scan(root, known: songsByPath)
                let found = Self.songsByPath(scan.songs + addedDuringScan)
                if found != songsByPath {
                    songsByPath = found
                    pathsByHash = Self.pathsByHash(found.values)
                    saveIndex()
                }
                unidentified = scan.unidentified
                isReachable = true
                hasScanned = true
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
    /// false if it has to wait because a file of the same size, which could be
    /// this song, hasn't been downloaded. Call `saveIndex()` after adding some.
    @discardableResult
    func add(_ data: Data, contentHash: String, name: String) async throws -> Bool {
        if !hasScanned {
            await scan()
        }
        if hasSong(contentHash) {
            return true
        }
        let candidates = unidentified.filter { $0.size == data.count }
        guard candidates.isEmpty else {
            for candidate in candidates {
                try FileManager.default.startDownloadingUbiquitousItem(at: root.appending(path: candidate.path))
            }
            return false
        }
        guard isReachable, adding.insert(contentHash).inserted else {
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

    func trash(_ song: Song) throws {
        try FileManager.default.trashItem(at: root.appending(path: song.path), resultingItemURL: nil)
        songsByPath[song.path] = nil
        if pathsByHash[song.contentHash] == song.path {
            // There may be another file of it.
            pathsByHash[song.contentHash] = songsByPath.values.first { $0.contentHash == song.contentHash }?.path
        }
    }

    /// Songs in the subfolder that the app copies to. The user can have put
    /// others elsewhere in the folder.
    var copies: [Song] { songsByPath.values.filter { $0.path.hasPrefix(Self.songsFolderName + "/") } }

    func saveIndex() {
        do {
            try FileManager.default.createDirectory(at: indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Index(version: Index.currentVersion, root: Self.indexedPath(of: root), songs: Array(songsByPath.values))).write(to: indexURL, options: .atomic)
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
        /// Change this when songs are hashed differently, so that everything is
        /// read again. The first version had no number, and SHA-256 hashes.
        static let currentVersion = 2

        let version: Int
        let root: String
        let songs: [Song]
    }

    /// The same whether the folder was just picked or comes from a bookmark,
    /// which follows symlinks.
    static func indexedPath(of root: URL) -> String { root.resolvingSymlinksInPath().path }

    static func songsByPath(_ songs: [Song]) -> [String: Song] {
        Dictionary(songs.map { ($0.path, $0) }, uniquingKeysWith: { _, last in last })
    }

    static func pathsByHash(_ songs: some Sequence<Song>) -> [String: String] {
        Dictionary(songs.map { ($0.contentHash, $0.path) }, uniquingKeysWith: { min($0, $1) })
    }

    func include(_ song: Song) {
        songsByPath[song.path] = song
        pathsByHash[song.contentHash] = song.path
        addedDuringScan.append(song)
    }
}
