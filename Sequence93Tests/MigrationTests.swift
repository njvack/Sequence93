import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct MigrationTests {
    /// A library written before loop settings existed has to open with its
    /// queue and bookmarks intact.
    @Test func versionOneLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionOne(synced: syncedURL, local: localURL)

        let container = try ModelContainer.appContainer(
            synced: ModelConfiguration(
                "synced",
                schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self]),
                url: syncedURL,
                cloudKitDatabase: .none
            ),
            local: ModelConfiguration(
                "local",
                schema: Schema([TrackerFileLocal.self]),
                url: localURL,
                cloudKitDatabase: .none
            )
        )
        let context = container.mainContext

        let playlist = try #require(try context.fetch(FetchDescriptor<Playlist>()).first)
        let entries = playlist.entries.sorted { $0.position < $1.position }
        #expect(entries.map { $0.trackerFile?.displayName } == ["a.mod", "b.mod"])
        #expect(entries.allSatisfy { $0.trackerFile?.loopSettings == nil })
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))

        let file = try #require(entries.first?.trackerFile)
        file.loopSettings = LoopSettings(repeats: 2)
        try context.save()
        #expect(file.loopSettings?.repeats == 2)
    }

    private func writeVersionOne(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV1.TrackerFile.self, SchemaV1.Playlist.self, SchemaV1.PlaylistEntry.self, TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV1.TrackerFile.self, SchemaV1.Playlist.self, SchemaV1.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration("local", schema: Schema([TrackerFileLocal.self]), url: local, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let playlist = SchemaV1.Playlist()
        context.insert(playlist)
        for (position, name) in ["a.mod", "b.mod"].enumerated() {
            let file = SchemaV1.TrackerFile(contentHash: name, displayName: name)
            context.insert(file)
            let entry = SchemaV1.PlaylistEntry(position: position, trackerFile: file)
            context.insert(entry)
            entry.playlist = playlist
        }
        context.insert(TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3])))
        try context.save()
    }
}
