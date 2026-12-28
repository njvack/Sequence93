import Foundation

/// Reads and writes the files of a `SongFolder`, off the main actor because
/// there can be thousands and the folder may be on a slow disk.
nonisolated struct FolderScan: Sendable {
    let songs: [SongFolder.Song]
    /// Files that haven't been downloaded, so their contents aren't known.
    let pendingCount: Int

    /// Files bigger than this aren't downloaded just to see what they are. Some
    /// video cameras name their files .mod too.
    private static let maxDownloadSize = 64_000_000

    /// Lists the modules in `root`, reading only those that aren't in `known`
    /// (by path) or have changed since. Asks for files that aren't on this Mac
    /// to be downloaded.
    @concurrent
    static func scan(_ root: URL, known: [String: SongFolder.Song]) async throws -> FolderScan {
        guard try root.checkResourceIsReachable(), let enumerator = FileManager.default.enumerator(atPath: root.path) else {
            throw CocoaError(.fileReadUnknown)
        }
        var songs: [SongFolder.Song] = []
        var pendingCount = 0
        while let path = enumerator.nextObject() as? String {
            let url = root.appending(path: path)
            if url.lastPathComponent.hasPrefix(".") {
                enumerator.skipDescendants()
                continue
            }
            // A file can go away or be unreadable; the rest still count.
            guard ModuleFile.isSupported(url), let found = try? song(at: path, in: root, contentHash: "") else {
                continue
            }
            if let old = known[path], old.size == found.size, old.modified == found.modified {
                songs.append(old)
            } else if !isDownloaded(url) {
                if found.size <= maxDownloadSize {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                    pendingCount += 1
                }
            } else if let data = try? Data(contentsOf: url) {
                songs.append(SongFolder.Song(
                    path: path,
                    contentHash: ModuleFileContents.hash(data),
                    size: found.size,
                    modified: found.modified
                ))
            }
        }
        return FolderScan(songs: songs.sorted { $0.path < $1.path }, pendingCount: pendingCount)
    }

    /// Describes the file at `path`. Throws if it isn't a file.
    static func song(at path: String, in root: URL, contentHash: String) throws -> SongFolder.Song {
        let attributes = try FileManager.default.attributesOfItem(atPath: root.appending(path: path).path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? Int,
              let modified = attributes[.modificationDate] as? Date else {
            throw CocoaError(.fileReadUnknown)
        }
        return SongFolder.Song(path: path, contentHash: contentHash, size: size, modified: modified)
    }

    /// Adds a file to the subfolder for songs, with a number after its name if
    /// that's taken by something else.
    @concurrent
    static func write(_ data: Data, contentHash: String, name: String, in root: URL) async throws -> SongFolder.Song {
        let folder = root.appending(path: SongFolder.songsFolderName, directoryHint: .isDirectory)
        // Without intermediates, so a missing folder isn't made again.
        if !FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        // Moved into place when it's complete, so that half a file never syncs.
        let temporary = folder.appending(path: ".\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try data.write(to: temporary)

        let base = URL(filePath: name).deletingPathExtension().lastPathComponent
        let suffix = URL(filePath: name).pathExtension
        var fileName = name
        var number = 1
        while true {
            let url = folder.appending(path: fileName)
            if !FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.moveItem(at: temporary, to: url)
                break
            }
            if isDownloaded(url), let existing = try? Data(contentsOf: url), existing == data {
                break
            }
            number += 1
            fileName = "\(base) \(number).\(suffix)"
        }
        return try song(at: "\(SongFolder.songsFolderName)/\(fileName)", in: root, contentHash: contentHash)
    }

    /// False if the file is in iCloud but not on this Mac. True for files that
    /// aren't in iCloud at all.
    static func isDownloaded(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        return values?.ubiquitousItemDownloadingStatus != .notDownloaded
    }
}
