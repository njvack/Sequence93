import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct AppSchemaTests {
    /// The app has to start even if it can't read the library, and must keep
    /// what was there.
    @Test func anUnreadableLibraryIsPutAside() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let notALibrary = Data(repeating: 0x41, count: 10_000)
        try notALibrary.write(to: syncedURL)

        let container = try open(in: folder)

        #expect(try PlaylistStore(context: container.mainContext, defaults: Fixtures.defaults()).queue.entries.isEmpty)
        let moved = try #require(try oldLibraries(in: folder).first).appending(path: "synced.store")
        #expect(try Data(contentsOf: moved) == notALibrary)
    }

    @Test func aLibraryIsKeptBetweenLaunches() throws {
        let folder = try Fixtures.folder()
        do {
            let container = try open(in: folder)
            let playlists = try PlaylistStore(context: container.mainContext, defaults: Fixtures.defaults())
            let file = TrackerFile(contentHash: "a", displayName: "a.mod")
            container.mainContext.insert(file)
            try playlists.create(named: "Mine", files: [file])
        }

        let container = try open(in: folder)

        // Nothing was put aside, on the first launch or since.
        #expect(try oldLibraries(in: folder).isEmpty)
        let playlists = try PlaylistStore(context: container.mainContext, defaults: Fixtures.defaults())
        #expect(playlists.playlists.first?.files.map(\.displayName) == ["a.mod"])
    }

    /// It would open, but its songs would all be missing.
    @Test func aLibraryWithSHA256HashesIsPutAside() throws {
        let folder = try Fixtures.folder()
        do {
            let container = try open(in: folder)
            container.mainContext.insert(TrackerFile(contentHash: String(repeating: "ab", count: 32), displayName: "a.mod"))
            try container.mainContext.save()
        }

        let container = try open(in: folder)

        #expect(try container.mainContext.fetch(FetchDescriptor<TrackerFile>()).isEmpty)
        let moved = try #require(try oldLibraries(in: folder).first).appending(path: "synced.store")
        #expect(FileManager.default.fileExists(atPath: moved.path))
    }

    private func oldLibraries(in folder: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Old Library") }
    }

    private func open(in folder: URL) throws -> ModelContainer {
        try ModelContainer.appContainerOrNew(
            synced: ModelConfiguration(
                "synced",
                schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self]),
                url: folder.appending(path: "synced.store"),
                cloudKitDatabase: .none
            ),
            local: ModelConfiguration(
                "local",
                schema: Schema([TrackerFileLocal.self, PlaylistDraft.self]),
                url: folder.appending(path: "local.store"),
                cloudKitDatabase: .none
            )
        )
    }
}
