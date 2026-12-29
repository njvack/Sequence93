import Foundation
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
    private(set) var unidentified: [Song] = [] {
        didSet { unidentifiedPaths = Set(unidentified.map(\.path)) }
    }
    /// Why some files couldn't be read, by path.
    private(set) var unreadable: [String: String] = [:]
    /// False while the folder can't be read, such as when its disk is ejected.
    private(set) var isReachable = true

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "folder")
    /// Changed one by one while songs are copied in, because rebuilding them
    /// each time would be slow with thousands of songs.
    private var songsByPath: [String: Song]
    private var pathsByHash: [String: String]
    private var unidentifiedPaths: Set<String> = []
    /// Where playlists say songs are, by content hash. It's the only way to know
    /// a file that hasn't been downloaded. Checked when the file is read.
    @ObservationIgnored private var claimedPaths: [String: String]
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
        let isCurrent = index?.version == Index.currentVersion && index?.root == Self.indexedPath(of: root)
        let songs = isCurrent ? index?.songs ?? [] : []
        claimedPaths = isCurrent ? index?.claimedPaths ?? [:] : [:]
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

    /// Whether the song is in the folder but not on this device, as far as we
    /// can tell from the playlists.
    func isAwaitingDownload(_ contentHash: String) -> Bool {
        guard !hasSong(contentHash), let path = claimedPaths[contentHash] else {
            return false
        }
        return unidentifiedPaths.contains(path)
    }

    /// Takes note of where a playlist says a song is. `paths` are different ways
    /// to read what it says. Returns whether that's new; call `saveIndex()` then.
    func claim(_ contentHash: String, at paths: [String]) -> Bool {
        guard !hasSong(contentHash),
              let path = paths.first(where: unidentifiedPaths.contains) ?? paths.first,
              claimedPaths[contentHash] != path else {
            return false
        }
        claimedPaths[contentHash] = path
        return true
    }

    /// Asks for the song to be downloaded, if it's here but not on this device.
    func startDownload(of contentHash: String) {
        guard let url = url(for: contentHash) ?? claimedURL(for: contentHash), !FolderScan.isDownloaded(url) else {
            return
        }
        do {
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
        } catch {
            Self.logger.error("Couldn't start a download: \(error)")
        }
    }

    /// Where the song is, if it's still there.
    func url(for contentHash: String) -> URL? {
        guard let path = pathsByHash[contentHash] else {
            return nil
        }
        let url = root.appending(path: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The song's data, or nil if it isn't here any more. If it's not on this
    /// device, throws rather than waits, after asking for it if `downloads` is true.
    func data(for contentHash: String, downloads: Bool) throws -> Data? {
        guard let url = url(for: contentHash) ?? claimedURL(for: contentHash) else {
            return nil
        }
        guard FolderScan.isDownloaded(url) else {
            if downloads {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
            throw AppError.notDownloaded(name: url.lastPathComponent)
        }
        let data = try Data(contentsOf: url)
        guard ModuleFileContents.hash(data) == contentHash else {
            return nil
        }
        if !hasSong(contentHash) {
            try note(url, contentHash: contentHash)
        }
        return data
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
                unreadable = scan.unreadable
                for (path, reason) in unreadable {
                    Self.logger.error("Couldn't read \(path): \(reason)")
                }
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
        try FileManager.default.moveToTrash(root.appending(path: song.path))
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
            try JSONEncoder().encode(Index(version: Index.currentVersion, root: Self.indexedPath(of: root), songs: Array(songsByPath.values), claimedPaths: claimedPaths)).write(to: indexURL, options: .atomic)
        } catch {
            Self.logger.error("Couldn't save the folder's index: \(error)")
        }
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
        let claimedPaths: [String: String]?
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

    /// Where a playlist says the song is, if there's a file there that we don't
    /// know to be something else.
    func claimedURL(for contentHash: String) -> URL? {
        guard let path = claimedPaths[contentHash], songsByPath[path] == nil else {
            return nil
        }
        let url = root.appending(path: path)
        return ModuleFile.isSupported(url) && FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func include(_ song: Song) {
        unidentified.removeAll { $0.path == song.path }
        songsByPath[song.path] = song
        pathsByHash[song.contentHash] = song.path
        addedDuringScan.append(song)
    }
}
