import Foundation
import OSLog
import SwiftData

extension ModelContainer {
    /// Opens the library. If this version can't use it, puts it aside and
    /// starts a new one. That's only logged: until 1.0, a library from an older
    /// version is nothing unusual.
    static func appContainer() throws -> ModelContainer {
        let syncedConfig = ModelConfiguration(
            "synced",
            schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self]),
            cloudKitDatabase: .none
        )
        let localConfig = ModelConfiguration(
            "local",
            schema: Schema([TrackerFileLocal.self, PlaylistDraft.self]),
            cloudKitDatabase: .none
        )
        return try appContainerOrNew(synced: syncedConfig, local: localConfig)
    }

    static func appContainerOrNew(
        synced: ModelConfiguration,
        local: ModelConfiguration
    ) throws -> ModelContainer {
        do {
            return try appContainer(synced: synced, local: local)
        } catch {
            let folder = try setAside([synced.url, local.url])
            Logger(subsystem: "vack.nate.Sequence93", category: "library")
                .notice("Started a new library. The old one is in \(folder.path, privacy: .public): \(error)")
            return try appContainer(synced: synced, local: local)
        }
    }

    /// Moves stores, with the files SQLite and SwiftData keep beside them, into
    /// a new folder next to them.
    private static func setAside(_ stores: [URL]) throws -> URL {
        let files = FileManager.default
        let parent = stores[0].deletingLastPathComponent()
        let folder = parent.appending(path: "Old Library \(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        for store in stores {
            let name = store.lastPathComponent
            let base = store.deletingPathExtension().lastPathComponent
            for file in [name, "\(name)-wal", "\(name)-shm", ".\(base)_SUPPORT"] {
                let url = parent.appending(path: file)
                if files.fileExists(atPath: url.path) {
                    try files.moveItem(at: url, to: folder.appending(path: file))
                }
            }
        }
        return folder
    }

    /// Opens the two stores.
    static func appContainer(synced: ModelConfiguration, local: ModelConfiguration) throws -> ModelContainer {
        let container = try ModelContainer(
            for: TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self, PlaylistDraft.self,
            configurations: synced, local
        )
        guard try !hasOldHashes(ModelContext(container)) else {
            throw OldHashes()
        }
        return container
    }

    /// Songs used to be identified by SHA-256. A library from then opens, but
    /// none of its songs would ever be found.
    private static func hasOldHashes(_ context: ModelContext) throws -> Bool {
        try context.fetch(FetchDescriptor<TrackerFile>()).contains { file in
            file.contentHash.count == 64 && file.contentHash.allSatisfy(\.isHexDigit)
        }
    }

    private struct OldHashes: Error {}
}
