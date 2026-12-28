import Foundation
import OSLog
import SwiftData

/// Records of the files the user has added: who they are (`TrackerFile`),
/// and where they are on this Mac (`TrackerFileLocal`).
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
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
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
            } catch {
                result.failures.append(.loadFailed(url: url, underlying: error))
            }
        }
        save()
        return result
    }

    /// Where `file` is now. Follows the file if it has been moved or renamed.
    func url(for file: TrackerFile) throws -> URL {
        guard let local = try local(for: file.contentHash), let bookmark = local.bookmarkData else {
            throw AppError.missingFile(name: file.displayName)
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: .withSecurityScope,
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

    func local(for hash: String) throws -> TrackerFileLocal? {
        var descriptor = FetchDescriptor<TrackerFileLocal>(predicate: #Predicate { $0.contentHash == hash })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func save() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Couldn't save the library: \(error)")
        }
    }
}
