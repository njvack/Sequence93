import Foundation

/// Reads and writes the playlists in the songs folder, off the main actor
/// because the folder may be on a slow disk.
nonisolated struct PlaylistFolder: Sendable {
    struct Entry: Sendable {
        /// The name of the file.
        let fileName: String
        let file: PlaylistFile
        /// Other versions that iCloud kept because two devices saved at once.
        let conflicts: [PlaylistFile]
        /// Files other services made for the same reason. They're in
        /// `conflicts` too.
        var conflictCopies: [String] = []
    }

    let entries: [Entry]
    /// False if some haven't been downloaded or couldn't be read. A playlist
    /// that isn't here may still exist then.
    let isComplete: Bool

    @concurrent
    static func read(in root: URL) async -> PlaylistFolder {
        let folder = url(in: root)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else {
            return PlaylistFolder(entries: [], isComplete: !FileManager.default.fileExists(atPath: folder.path))
        }
        var entries: [Entry] = []
        var isComplete = true
        for name in names.sorted() where !name.hasPrefix(".") {
            let url = folder.appending(path: name)
            guard ["m3u8", "m3u"].contains(url.pathExtension.lowercased()) else {
                continue
            }
            // Unlike songs, there are few of these and all are needed.
            guard FolderScan.isDownloaded(url) else {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                isComplete = false
                continue
            }
            guard let file = read(url) else {
                isComplete = false
                continue
            }
            let conflicts = (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).compactMap { read($0.url) }
            entries.append(Entry(fileName: name, file: file, conflicts: conflicts))
        }
        return PlaylistFolder(entries: entries, isComplete: isComplete)
    }

    /// Writes a playlist in one step. Moves the file first if its name should
    /// change. Returns the name it got, which has a number if another file has
    /// that name.
    @concurrent
    static func write(_ file: PlaylistFile, replacing oldName: String?, in root: URL) async throws -> String {
        let folder = url(in: root)
        if !FileManager.default.fileExists(atPath: folder.path) {
            // Without intermediates, so a missing songs folder isn't made again.
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        let base = PlaylistFile.fileName(for: file.name ?? "")
        var name = "\(base).\(PlaylistFile.fileExtension)"
        var number = 1
        while name != oldName, FileManager.default.fileExists(atPath: folder.appending(path: name).path) {
            // Only the capitals changed, on a disk that ignores them.
            if let oldName, name.lowercased() == oldName.lowercased() {
                break
            }
            number += 1
            name = "\(base) \(number).\(PlaylistFile.fileExtension)"
        }
        let url = folder.appending(path: name)
        if let oldName, oldName != name {
            let old = folder.appending(path: oldName)
            if FileManager.default.fileExists(atPath: old.path) {
                try FileManager.default.moveItem(at: old, to: url)
            }
        }
        try Data(file.text.utf8).write(to: url, options: .atomic)
        return name
    }

    /// Call when the conflicting versions have been merged and saved.
    @concurrent
    static func resolveConflicts(of name: String, in root: URL) async throws {
        let url = url(in: root).appending(path: name)
        for version in NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? [] {
            version.isResolved = true
        }
        try NSFileVersion.removeOtherVersionsOfItem(at: url)
    }

    @concurrent
    static func trash(_ name: String, in root: URL) async throws {
        try FileManager.default.trashItem(at: url(in: root).appending(path: name), resultingItemURL: nil)
    }

    private static func url(in root: URL) -> URL {
        root.appending(path: PlaylistFile.folderName, directoryHint: .isDirectory)
    }

    private static func read(_ url: URL) -> PlaylistFile? {
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        // Plain .m3u files are often in an older encoding.
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return nil
        }
        return PlaylistFile(text: text)
    }
}
