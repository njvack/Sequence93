import Foundation
import Observation
import OSLog
import SwiftData

/// Records of the files the user has added: who they are (`TrackerFile`),
/// and where they are on this Mac (`TrackerFileLocal`). It can also keep copies
/// of them in a folder the user picks (`SongFolder`).
@Observable
final class TrackLibrary {
    struct ImportResult {
        var files: [TrackerFile] = []
        var failures: [AppError] = []
    }

    struct Position {
        let subsong: Int
        let order: Int
        let row: Int
    }

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "library")
    private static let folderBookmarkKey = "songFolderBookmark"
    /// How many files to add between saves.
    private static let importBatchSize = 50
    private static let keepsCopiesKey = "copiesSongsToFolder"

    /// The user's folder, or nil if there isn't one or it can't be found.
    private(set) var folder: SongFolder?
    /// Whether the user picked a folder that can't be found now.
    private(set) var isFolderMissing = false
    /// Whether the user has picked a folder, even if it can't be found now.
    var hasFolder: Bool { folder != nil || isFolderMissing }
    /// Whether songs are copied into the folder. Songs that are in it are found
    /// there either way.
    var keepsCopies: Bool {
        didSet { defaults.set(keepsCopies, forKey: Self.keepsCopiesKey) }
    }

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let folderIndexURL: URL

    init(context: ModelContext, defaults: UserDefaults, folderIndexURL: URL) {
        self.context = context
        self.defaults = defaults
        self.folderIndexURL = folderIndexURL
        keepsCopies = defaults.object(forKey: Self.keepsCopiesKey) as? Bool ?? true
    }

    // MARK: - The folder

    /// Opens the folder from last time, if there is one.
    func openFolder() {
        guard folder == nil, let bookmark = defaults.data(forKey: Self.folderBookmarkKey) else {
            return
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: BookmarkOptions.resolvingQuietly,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            isFolderMissing = true
            return
        }
        isFolderMissing = false
        folder = SongFolder(root: url, indexURL: folderIndexURL)
        // Keep the old bookmark if this fails: it still resolved.
        if isStale, let fresh = try? url.bookmarkData(options: BookmarkOptions.folder) {
            defaults.set(fresh, forKey: Self.folderBookmarkKey)
        }
    }

    /// Uses `url` from now on. Songs in the last folder stay there.
    func setFolder(_ url: URL) throws {
        // First, because a bookmark can only be made while the folder is open.
        let folder = SongFolder(root: url, indexURL: folderIndexURL)
        defaults.set(try url.bookmarkData(options: BookmarkOptions.folder), forKey: Self.folderBookmarkKey)
        self.folder = folder
        isFolderMissing = false
    }

    /// Stops using the folder, and leaves everything in it.
    func forgetFolder() {
        defaults.removeObject(forKey: Self.folderBookmarkKey)
        folder = nil
        isFolderMissing = false
    }

    /// Finds out what's in the folder now. If it can't be read, stops using it
    /// until `openFolder()` finds it again: it may have moved, or be on a disk
    /// that's ejected.
    func scanFolder() async {
        guard let folder else {
            return
        }
        await folder.scan()
        if !folder.isReachable, self.folder === folder {
            self.folder = nil
            isFolderMissing = true
        }
    }

    /// Copies `files` into the folder, except those that are there already.
    /// Returns the ones that can't be found anywhere.
    func copyToFolder(_ files: [TrackerFile]) async -> [TrackerFile] {
        guard let folder else {
            return []
        }
        defer { folder.saveIndex() }
        var missing: [TrackerFile] = []
        for file in files where !folder.hasSong(file.contentHash) && !folder.isAwaitingDownload(file.contentHash) {
            // Either can change while this is going.
            guard keepsCopies, self.folder === folder else {
                return []
            }
            // Don't ask the user to connect to a server for this.
            guard let url = try? originalURL(for: file, isQuiet: true) else {
                missing.append(file)
                continue
            }
            do {
                guard let data = try await ModuleFileContents.data(at: url, matching: file.contentHash) else {
                    Self.logger.error("Not copying a file that has changed since it was added")
                    continue
                }
                try await folder.add(data, contentHash: file.contentHash, name: file.displayName)
            } catch {
                Self.logger.error("Couldn't copy a song: \(error)")
            }
        }
        // Some may have turned up while the others were being copied.
        return missing.filter { !folder.hasSong($0.contentHash) }
    }

    /// Moves the copies the app has made to the Trash, except those of songs
    /// whose originals can't be found or have changed: they may be the only
    /// ones. Returns how many were left, or nil if it was interrupted.
    func clearCopies() async throws -> Int? {
        guard let folder else {
            return nil
        }
        defer { folder.saveIndex() }
        for (hash, songs) in Dictionary(grouping: folder.copies, by: \.contentHash) {
            var original: Data?
            if let file = try file(for: hash),
               let url = try? originalURL(for: file, isQuiet: true),
               !folder.contains(url) {
                original = try? await ModuleFileContents.data(at: url, matching: hash)
            }
            guard !keepsCopies, self.folder === folder else {
                return nil
            }
            if original != nil {
                try songs.forEach(folder.trash)
            }
        }
        return folder.copies.count
    }

    // MARK: - Files

    /// Adds the modules among `urls` (looking inside folders), or finds the
    /// existing records if they've been added before. Unsupported files are
    /// only an error when there is nothing else to add.
    func importFiles(at urls: [URL]) async -> ImportResult {
        var result = ImportResult()
        // Until the end, because a folder's files can only be read while the
        // folder can.
        let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        let modules = await Self.findModules(in: urls)
        if modules.isEmpty, let first = urls.first {
            result.failures.append(.unsupportedFile(url: first))
        }
        for url in modules {
            do {
                let contents = try await ModuleFileContents.read(url)
                result.files.append(try record(contents))
                await keepCopy(contents, at: url)
                // Looking up a song gets slower with every record that hasn't
                // been saved.
                if result.files.count.isMultiple(of: Self.importBatchSize) {
                    save()
                }
            } catch {
                result.failures.append(.loadFailed(url: url, underlying: error))
            }
        }
        save()
        folder?.saveIndex()
        return result
    }

    /// The module itself, from the folder or else from where it was added. If
    /// it's in the folder but not on this Mac, throws, after asking for it to be
    /// downloaded if `downloads` is true.
    func data(for file: TrackerFile, downloads: Bool) throws -> Data {
        var folderError: (any Error)?
        do {
            if let data = try folder?.data(for: file.contentHash, downloads: downloads) {
                return data
            }
        } catch {
            folderError = error
        }
        do {
            return try ModuleFileContents.data(at: try originalURL(for: file))
        } catch {
            throw folderError ?? error
        }
    }

    /// Gets `file` ready to play, if it's in the folder but not on this device.
    func startDownload(of file: TrackerFile) {
        folder?.startDownload(of: file.contentHash)
    }

    /// Where `file` is now: in the folder, or else where it was added.
    func url(for file: TrackerFile) throws -> URL {
        try folder?.url(for: file.contentHash) ?? originalURL(for: file)
    }

    /// Where the file that was added is now. Follows it if it has been moved or
    /// renamed. If it's quiet, never asks the user to connect to a server.
    func originalURL(for file: TrackerFile, isQuiet: Bool = false) throws -> URL {
        guard let local = try local(for: file.contentHash), let bookmark = local.bookmarkData else {
            throw AppError.missingFile(name: file.displayName)
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: isQuiet ? BookmarkOptions.resolvingQuietly : BookmarkOptions.resolving,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            throw AppError.missingFile(name: file.displayName)
        }
        if isStale {
            // Keep the old bookmark if this fails: it still resolved.
            if let fresh = try? ModuleFileContents.bookmark(for: url) {
                local.bookmarkData = fresh
                save()
            }
        }
        return url
    }

    func file(for hash: String) throws -> TrackerFile? {
        var descriptor = FetchDescriptor<TrackerFile>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// The song with `hash`, or a new record of it if a playlist from another
    /// device has a song that was never added here.
    func file(for hash: String, orNewNamed name: String, title: String?) throws -> TrackerFile {
        if let file = try file(for: hash) {
            return file
        }
        let file = TrackerFile(contentHash: hash, displayName: name, moduleTitle: title)
        context.insert(file)
        return file
    }

    func save() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Couldn't save the library: \(error)")
        }
    }

    func allFiles() throws -> [TrackerFile] {
        try context.fetch(FetchDescriptor<TrackerFile>())
    }

    func lastPosition(in file: TrackerFile) -> Position? {
        guard let local = try? local(for: file.contentHash) else {
            return nil
        }
        return Position(subsong: local.lastPlayedSubsong, order: local.lastPlayedOrder, row: local.lastPlayedRow)
    }

    func setLastPosition(_ position: Position, in file: TrackerFile) {
        guard let local = try? local(for: file.contentHash) else {
            return
        }
        local.lastPlayedSubsong = position.subsong
        local.lastPlayedOrder = position.order
        local.lastPlayedRow = position.row
        save()
    }

    /// Nil goes back to the default.
    func setLoopSettings(_ settings: LoopSettings?, in file: TrackerFile) {
        file.loopSettings = settings
        file.loopChanged = changeDate(after: file.loopChanged)
        save()
    }

    /// Nil goes back to the default.
    func setStereoSeparation(_ percent: Int?, in file: TrackerFile) {
        file.stereoSeparation = percent
        file.stereoSeparationChanged = changeDate(after: file.stereoSeparationChanged)
        save()
    }

    /// Nil removes the adjustment.
    func setVolumeOffset(_ decibels: Int?, in file: TrackerFile) {
        file.volumeOffset = decibels
        file.volumeOffsetChanged = changeDate(after: file.volumeOffsetChanged)
        save()
    }

    func setLoudness(_ loudness: Loudness, in file: TrackerFile) {
        file.loudness = loudness
        save()
    }
}

// MARK: - Private

private extension TrackLibrary {
    // Off the main actor: a big folder takes a while to walk.
    @concurrent
    nonisolated static func findModules(in urls: [URL]) async -> [URL] {
        ModuleFile.modules(in: urls)
    }

    func record(_ contents: ModuleFileContents) throws -> TrackerFile {
        let hash = contents.contentHash
        if let local = try local(for: hash) {
            local.bookmarkData = contents.bookmark
        } else {
            context.insert(TrackerFileLocal(contentHash: hash, bookmarkData: contents.bookmark))
        }

        if let existing = try file(for: hash) {
            existing.displayName = contents.fileName
            return existing
        }
        let file = TrackerFile(contentHash: hash, displayName: contents.fileName, moduleTitle: contents.title)
        context.insert(file)
        return file
    }

    /// Puts a song that has just been added in the folder. If that fails it
    /// plays from where it is, and is copied another time.
    func keepCopy(_ contents: ModuleFileContents, at url: URL) async {
        guard let folder else {
            return
        }
        do {
            if folder.contains(url) {
                try folder.note(url, contentHash: contents.contentHash)
            } else if keepsCopies {
                try await folder.add(contents.data, contentHash: contents.contentHash, name: contents.fileName)
            }
        } catch {
            Self.logger.error("Couldn't copy a song: \(error)")
        }
    }

    /// Now, in whole seconds as in the files, but always later than the last
    /// change, even if that was made on a device whose clock is ahead.
    func changeDate(after last: Date?) -> Date {
        let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
        return last.map { max(now, $0 + 1) } ?? now
    }

    func local(for hash: String) throws -> TrackerFileLocal? {
        var descriptor = FetchDescriptor<TrackerFileLocal>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

}
