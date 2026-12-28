import Foundation
import Observation
import OSLog
import SwiftData

/// Records of the files the user has added: who they are (`TrackerFile`), what's
/// in them (`TrackerFileData`), and where the originals are on this Mac
/// (`TrackerFileLocal`).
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
    /// Whether to copy songs. When it's off, copies already made are still used.
    var keepsCopies = true
    /// The content hashes of songs that have been copied.
    private(set) var copiedHashes: Set<String> = []
    /// Bytes in each copy, by content hash. Only those that have been measured.
    private var copySizes: [String: Int] = [:]

    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
        do {
            copiedHashes = try fetchCopiedHashes()
        } catch {
            Self.logger.error("Couldn't look for copies: \(error)")
        }
    }

    /// Adds the modules among `urls` (looking inside folders), or finds the
    /// existing records if they've been added before. Unsupported files are
    /// only an error when there is nothing else to add.
    func importFiles(at urls: [URL]) async -> ImportResult {
        var result = ImportResult()
        let modules = await Self.findModules(in: urls)
        if modules.isEmpty, let first = urls.first {
            result.failures.append(.unsupportedFile(url: first))
        }
        for url in modules {
            do {
                let contents = try await ModuleFileContents.read(url)
                result.files.append(try record(contents))
                // One at a time, so a big folder isn't all in memory at once.
                if keepsCopies {
                    try keepCopy(contents.data, hash: contents.contentHash)
                } else {
                    save()
                }
            } catch {
                result.failures.append(.loadFailed(url: url, underlying: error))
            }
        }
        return result
    }

    /// Copies in the originals of songs that were added before the library kept
    /// copies. Returns the songs whose originals can't be found. They stay in
    /// the library, and are tried again next time.
    func copyOriginals() async throws -> [TrackerFile] {
        var missing: [TrackerFile] = []
        copiedHashes = try fetchCopiedHashes()
        let uncopied = try context.fetch(FetchDescriptor<TrackerFile>()).filter { !copiedHashes.contains($0.contentHash) }
        for file in uncopied {
            // It can be turned off while this is going.
            guard keepsCopies else {
                return []
            }
            // Don't ask the user to connect to a server for this.
            guard let url = try? url(for: file, options: [.withoutUI, .withoutMounting]) else {
                missing.append(file)
                continue
            }
            do {
                guard let data = try await ModuleFileContents.data(at: url, matching: file.contentHash) else {
                    Self.logger.error("Not copying a file that has changed since it was added")
                    continue
                }
                // Or while the file was being read.
                if keepsCopies {
                    try keepCopy(data, hash: file.contentHash)
                }
            } catch {
                Self.logger.error("Couldn't copy a file: \(error)")
            }
        }
        // Some may have been added again while the others were being read.
        return missing.filter { !copiedHashes.contains($0.contentHash) }
    }

    /// Bytes in all the copies, or nil until `measureCopies()` has run.
    var copiedBytes: Int? {
        let sizes = copiedHashes.compactMap { copySizes[$0] }
        return sizes.count == copiedHashes.count ? sizes.reduce(0, +) : nil
    }

    /// Finds the size of the copies that weren't made since launch. That means
    /// reading them, so it's only done when someone wants to know.
    func measureCopies() async throws {
        var sizes: [String: Int] = [:]
        for hash in copiedHashes where copySizes[hash] == nil {
            try Task.checkCancellation()
            sizes[hash] = try copy(for: hash)?.data?.count ?? 0
            // Let the UI in between files.
            await Task.yield()
        }
        copySizes.merge(sizes) { current, _ in current }
    }

    /// Deletes the copies of songs that can play from their originals. A copy
    /// is kept if its original can't be found or has changed, because it's the
    /// only one. Returns how many were kept, or nil if copying was turned back
    /// on before it finished.
    func clearCopies() async throws -> Int? {
        var kept = 0
        for file in try context.fetch(FetchDescriptor<TrackerFile>()) where copiedHashes.contains(file.contentHash) {
            let hash = file.contentHash
            var original: Data?
            if let url = try? url(for: file, options: [.withoutUI, .withoutMounting]) {
                original = try? await ModuleFileContents.data(at: url, matching: hash)
            }
            guard !keepsCopies else {
                return nil
            }
            guard original != nil else {
                kept += 1
                continue
            }
            if let copy = try copy(for: hash) {
                context.delete(copy)
            }
            if save() {
                copiedHashes.remove(hash)
                copySizes[hash] = nil
            }
        }
        return kept
    }

    /// The module itself: the library's copy or, if there isn't one, the original.
    func data(for file: TrackerFile) throws -> Data {
        let hash = file.contentHash
        if let data = try copy(for: hash)?.data {
            return data
        }
        let data = try ModuleFileContents.data(at: try url(for: file))
        // An original that has been changed still plays, but it isn't this song.
        if keepsCopies, ModuleFileContents.hash(data) == hash {
            try keepCopy(data, hash: hash)
        }
        return data
    }

    /// Where the original of `file` is now. Follows it if it has been moved or
    /// renamed.
    func url(for file: TrackerFile, options: URL.BookmarkResolutionOptions = []) throws -> URL {
        guard let local = try local(for: file.contentHash), let bookmark = local.bookmarkData else {
            throw AppError.missingFile(name: file.displayName)
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: options.union(.withSecurityScope),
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
        save()
    }

    /// Nil goes back to the default.
    func setStereoSeparation(_ percent: Int?, in file: TrackerFile) {
        file.stereoSeparation = percent
        save()
    }

    /// Nil removes the adjustment.
    func setVolumeOffset(_ decibels: Int?, in file: TrackerFile) {
        file.volumeOffset = decibels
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
        let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        return ModuleFile.modules(in: urls)
    }

    func record(_ contents: ModuleFileContents) throws -> TrackerFile {
        let hash = contents.contentHash
        if let local = try local(for: hash) {
            local.bookmarkData = contents.bookmark
        } else {
            context.insert(TrackerFileLocal(contentHash: hash, bookmarkData: contents.bookmark))
        }

        var descriptor = FetchDescriptor<TrackerFile>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            existing.displayName = contents.fileName
            return existing
        }
        let file = TrackerFile(contentHash: hash, displayName: contents.fileName, moduleTitle: contents.title)
        context.insert(file)
        return file
    }

    func fetchCopiedHashes() throws -> Set<String> {
        var copies = FetchDescriptor<TrackerFileData>()
        copies.propertiesToFetch = [\.contentHash]
        return Set(try context.fetch(copies).map(\.contentHash))
    }

    /// Stores and saves `data`, unless there's already a copy.
    func keepCopy(_ data: Data, hash: String) throws {
        if let existing = try copy(for: hash) {
            if existing.data == nil {
                existing.data = data
            }
        } else {
            context.insert(TrackerFileData(contentHash: hash, data: data))
        }
        if save() {
            copiedHashes.insert(hash)
            copySizes[hash] = data.count
        }
    }

    func copy(for hash: String) throws -> TrackerFileData? {
        var descriptor = FetchDescriptor<TrackerFileData>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func local(for hash: String) throws -> TrackerFileLocal? {
        var descriptor = FetchDescriptor<TrackerFileLocal>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    @discardableResult
    func save() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            Self.logger.error("Couldn't save the library: \(error)")
            return false
        }
    }
}
