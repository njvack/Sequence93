import Foundation
import OSLog

/// Keeps the saved playlists and the files in the library folder in step. It
/// remembers each playlist as it was when both last agreed, which is how it
/// knows what has changed on each side.
final class PlaylistSync {
    private struct Known: Codable {
        var fileName: String
        var name: String
        var songs: [String]
        /// When the file was first found to be gone.
        var missingSince: Date?
        /// Whether the user has deleted it here, and the file has to go too.
        var isDeleted = false
    }

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "playlists")
    /// How long a file has to be gone before its playlist is deleted here. It
    /// may only be on its way.
    private static let deletionDelay: TimeInterval = 60

    private let playlists: PlaylistStore
    private let library: TrackLibrary
    private let stateURL: URL
    /// By playlist ID.
    private var known: [String: Known]

    init(playlists: PlaylistStore, library: TrackLibrary, stateURL: URL) {
        self.playlists = playlists
        self.library = library
        self.stateURL = stateURL
        known = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode([String: Known].self, from: $0) } ?? [:]
    }

    /// Call when the user picks another folder: nothing is known about that.
    func forget() {
        known = [:]
        saveState()
    }

    /// Call when the user deletes a playlist. A playlist that's only absent,
    /// such as after starting a new library, comes back from the folder.
    func noteDeletion(of id: SongList.ID) {
        known[id]?.isDeleted = true
        saveState()
    }

    /// Brings both sides up to date. Returns the names of playlists that were
    /// reordered on both, for which the folder's order was used.
    func sync(now: Date = Date()) async -> [String] {
        guard let folder = library.folder else {
            return []
        }
        let found = await PlaylistFolder.read(in: folder.root)
        guard library.folder === folder else {
            return []
        }
        var reordered: [String] = []
        let entries = entriesByID(found.entries)
        noteClaims(in: found.entries, of: folder)
        for (id, entry) in entries.sorted(by: { $0.key < $1.key }) {
            do {
                if try await sync(entry, id: id, in: folder) {
                    reordered.append(playlists.list(withID: id)?.title ?? "")
                }
            } catch {
                Self.logger.error("Couldn't sync a playlist: \(error)")
            }
        }
        await syncMissing(besides: entries, isComplete: found.isComplete, now: now, in: folder)
        saveState()
        return reordered
    }
}

// MARK: - Private

private extension PlaylistSync {
    /// Decides which playlist each file is. A file with no ID is the one we knew
    /// by its name, or else gets an ID made from its name, so that every device
    /// gives it the same one. So does a duplicate made in Finder.
    func entriesByID(_ entries: [PlaylistFolder.Entry]) -> [String: PlaylistFolder.Entry] {
        var result: [String: PlaylistFolder.Entry] = [:]
        for (id, group) in Dictionary(grouping: entries, by: { $0.file.id }) {
            guard let id else {
                for entry in group {
                    let knownID = known.first { $0.value.fileName == entry.fileName }?.key
                    result[knownID ?? Self.id(forFileNamed: entry.fileName)] = entry
                }
                continue
            }
            // The one we knew, or else the one with the shortest name: copies
            // have something added.
            let sorted = group.sorted { ($0.fileName.count, $0.fileName) < ($1.fileName.count, $1.fileName) }
            let original = sorted.first { $0.fileName == known[id]?.fileName } ?? sorted[0]
            let others = sorted.filter { $0.fileName != original.fileName }
            let conflicts = others.filter { Self.isConflictCopy($0.fileName) }
            result[id] = PlaylistFolder.Entry(
                fileName: original.fileName,
                file: original.file,
                conflicts: original.conflicts + conflicts.map(\.file),
                conflictCopies: conflicts.map(\.fileName)
            )
            for copy in others where !Self.isConflictCopy(copy.fileName) {
                result[Self.id(forFileNamed: copy.fileName)] = copy
            }
        }
        return result
    }

    /// Dropbox adds "conflicted copy" and Syncthing ".sync-conflict-".
    static func isConflictCopy(_ fileName: String) -> Bool {
        fileName.localizedCaseInsensitiveContains("conflicted copy") || fileName.contains(".sync-conflict-")
    }

    static func id(forFileNamed name: String) -> String {
        "file-\(ModuleFileContents.hash(Data("Sequence93 playlist \(name)".utf8)))"
    }

    /// Returns true if both sides had been reordered.
    func sync(_ entry: PlaylistFolder.Entry, id: String, in folder: SongFolder) async throws -> Bool {
        let base = known[id]
        let theirs = entry.file.songs.map { key(for: $0, in: folder) }
        let theirName = name(of: entry)
        let list = playlists.list(withID: id)

        // Deleted here while the folder was away. If it has changed since,
        // that counts for more.
        if list == nil, let base, base.isDeleted, base.songs == theirs, base.name == theirName {
            try await PlaylistFolder.trash(entry.fileName, in: folder.root)
            known[id] = nil
            return false
        }

        let ours = list?.savedFiles.map(\.contentHash)
        var songs = theirs
        var isOrderConflict = false
        if let ours, ours != theirs {
            let merge = PlaylistMerge(base: base?.songs ?? [], ours: ours, theirs: theirs)
            songs = merge.songs
            isOrderConflict = merge.isOrderConflict
        }
        for conflict in entry.conflicts {
            let merge = PlaylistMerge(
                base: base?.songs ?? [],
                ours: songs,
                theirs: conflict.songs.map { key(for: $0, in: folder) }
            )
            songs = merge.songs
            isOrderConflict = isOrderConflict || merge.isOrderConflict
        }
        let name = if let list, let base, theirName == base.name { list.title } else { theirName }

        if songs != ours || name != list?.title {
            let info = Dictionary(
                ([entry.file] + entry.conflicts).flatMap(\.songs).map { (key(for: $0, in: folder), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let files = try songs.map { key in
                try library.file(for: key, orNewNamed: info[key].map(Self.fileName) ?? key, title: info[key]?.title)
            }
            if let list {
                list.replaceSaved(with: files)
                if list.title != name {
                    playlists.rename(list, to: name)
                }
            } else {
                try playlists.add(id: id, named: name, files: files)
            }
        }

        var fileName = entry.fileName
        // It's a duplicate made in Finder, which needs its own.
        let hasOtherID = entry.file.id != nil && entry.file.id != id
        if entry.file.isWritable {
            if songs != theirs || name != theirName || !entry.conflicts.isEmpty || hasOtherID {
                fileName = try await write(id: id, name: name, songs: songs, replacing: entry, in: folder)
            }
            if !entry.conflicts.isEmpty {
                try await PlaylistFolder.resolveConflicts(of: fileName, in: folder.root)
                for copy in entry.conflictCopies {
                    try await PlaylistFolder.trash(copy, in: folder.root)
                }
            }
            known[id] = Known(fileName: fileName, name: name, songs: songs)
        } else {
            // Our changes stay here until the app is updated.
            known[id] = Known(fileName: fileName, name: theirName, songs: theirs)
        }
        return isOrderConflict
    }

    /// Playlists with no file: new here, or deleted from the folder.
    func syncMissing(
        besides entries: [String: PlaylistFolder.Entry],
        isComplete: Bool,
        now: Date,
        in folder: SongFolder
    ) async {
        // Until everything has been downloaded, they may be there already.
        guard isComplete else {
            return
        }
        // Everything going at once is more likely a problem with the folder
        // than a wish to delete it all, so put the files back.
        if entries.isEmpty, known.count > 1 {
            known = [:]
        }
        for id in known.keys where entries[id] == nil && playlists.list(withID: id) == nil {
            known[id] = nil
        }
        for list in playlists.playlists where entries[list.id] == nil {
            let songs = list.savedFiles.map(\.contentHash)
            if var base = known[list.id], base.songs == songs, base.name == list.title, !list.isEdited {
                guard let missingSince = base.missingSince else {
                    base.missingSince = now
                    known[list.id] = base
                    continue
                }
                if now.timeIntervalSince(missingSince) >= Self.deletionDelay {
                    playlists.delete(list)
                    known[list.id] = nil
                }
                continue
            }
            do {
                let name = list.title
                let fileName = try await write(id: list.id, name: name, songs: songs, replacing: nil, in: folder)
                known[list.id] = Known(fileName: fileName, name: name, songs: songs)
            } catch {
                Self.logger.error("Couldn't write a playlist: \(error)")
            }
        }
    }

    func write(
        id: String,
        name: String,
        songs: [String],
        replacing entry: PlaylistFolder.Entry?,
        in folder: SongFolder
    ) async throws -> String {
        let old = Dictionary(
            (entry?.file.songs ?? []).map { (key(for: $0, in: folder), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let lines = try songs.map { key in
            let file = try library.file(for: key)
            let name = file?.displayName ?? key
            // The path is a hint for other players. If the song isn't in the
            // folder, it's where the song would go.
            let path = folder.path(for: key).map { "../\($0)" }
                ?? old[key]?.path
                ?? (key.hasPrefix(PlaylistFile.pathPrefix)
                    ? String(key.dropFirst(PlaylistFile.pathPrefix.count))
                    : "../\(SongFolder.songsFolderName)/\(name)")
            return PlaylistFile.Song(key: key, path: path, title: file?.moduleTitle ?? name)
        }
        let file = PlaylistFile(version: PlaylistFile.currentVersion, id: id, name: name, songs: lines)
        return try await PlaylistFolder.write(file, replacing: entry?.fileName, in: folder.root)
    }

    /// The name inside the file is only right as long as the file hasn't been
    /// renamed.
    func name(of entry: PlaylistFolder.Entry) -> String {
        let fileName = URL(filePath: entry.fileName).deletingPathExtension().lastPathComponent
        if let name = entry.file.name, PlaylistFile.fileName(for: name) == fileName {
            return name
        }
        return fileName
    }

    /// A song that another player added has only a path. If that's a song in the
    /// folder, we know its hash.
    func key(for song: PlaylistFile.Song, in folder: SongFolder) -> String {
        guard song.key.hasPrefix(PlaylistFile.pathPrefix) else {
            return song.key
        }
        return Self.paths(of: song).lazy.compactMap(folder.contentHash).first ?? song.key
    }

    /// Lets the folder know which songs its files are, for those that haven't
    /// been downloaded.
    func noteClaims(in entries: [PlaylistFolder.Entry], of folder: SongFolder) {
        var hasNews = false
        for song in entries.flatMap(\.file.songs) where !song.key.hasPrefix(PlaylistFile.pathPrefix) {
            if folder.claim(song.key, at: Self.paths(of: song)) {
                hasNews = true
            }
        }
        if hasNews {
            folder.saveIndex()
        }
    }

    /// Where the song could be, relative to the folder. Some players escape
    /// paths and some don't.
    static func paths(of song: PlaylistFile.Song) -> [String] {
        [song.path, song.path.removingPercentEncoding ?? song.path].compactMap(resolve)
    }

    /// Turns a path relative to the playlists into one relative to the folder.
    static func resolve(_ path: String) -> String? {
        guard !path.hasPrefix("/") else {
            return nil
        }
        var parts = [Substring(PlaylistFile.folderName)]
        for part in path.replacing("\\", with: "/").split(separator: "/") where part != "." {
            if part != ".." {
                parts.append(part)
            } else if parts.popLast() == nil {
                return nil
            }
        }
        return parts.joined(separator: "/")
    }

    static func fileName(of song: PlaylistFile.Song) -> String {
        URL(filePath: song.path).lastPathComponent
    }

    func saveState() {
        do {
            try FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(known).write(to: stateURL, options: .atomic)
        } catch {
            Self.logger.error("Couldn't save what's known of the playlists: \(error)")
        }
    }
}
