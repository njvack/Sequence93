import Foundation
import SwiftData
import Testing
@testable import Sequence93

/// Two libraries that share a folder, as if on two Macs.
@MainActor
struct PlaylistSyncTests {
    @MainActor
    private final class Device {
        let container: ModelContainer
        let playlists: PlaylistStore
        let library: TrackLibrary
        let sync: PlaylistSync

        init(root: URL, stateURL: URL) throws {
            let defaults = Fixtures.defaults()
            container = try Fixtures.container()
            playlists = try PlaylistStore(context: container.mainContext, defaults: defaults)
            library = TrackLibrary(
                context: container.mainContext,
                defaults: defaults,
                folderIndexURL: stateURL.appendingPathExtension("index")
            )
            try library.setFolder(root)
            sync = PlaylistSync(playlists: playlists, library: library, stateURL: stateURL)
        }

        @discardableResult
        func update(after seconds: TimeInterval = 0) async -> [String] {
            await library.scanFolder()
            return await sync.sync(now: Date() + seconds)
        }

        func files(_ titles: String) throws -> [TrackerFile] {
            try titles.map { title in
                let hash = ModuleFileContents.hash(Fixtures.mod(title: String(title)))
                return try library.file(for: hash, orNewNamed: "\(title).mod", title: String(title))
            }
        }

        /// Titles of the songs, one letter each.
        func songs(_ name: String) -> String? {
            playlists.playlists.first { $0.title == name }?.files.compactMap(\.moduleTitle).joined()
        }

        func list(_ name: String) throws -> SongList {
            try #require(playlists.playlists.first { $0.title == name })
        }
    }

    private let root: URL
    private let mac: Device
    private let other: Device

    init() throws {
        root = try Fixtures.folder()
        let states = try Fixtures.folder()
        mac = try Device(root: root, stateURL: states.appending(path: "mac"))
        other = try Device(root: root, stateURL: states.appending(path: "other"))
        try FileManager.default.createDirectory(at: root.appending(path: "Songs"), withIntermediateDirectories: true)
        for title in "abcde" {
            try Fixtures.mod(title: String(title)).write(to: root.appending(path: "Songs/\(title).mod"))
        }
    }

    private func share(_ songs: String) async throws {
        try mac.playlists.create(named: "Mine", files: try mac.files(songs))
        await mac.update()
        await other.update()
    }

    private var playlistFiles: [String] {
        get throws { try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Playlists").path).filter { !$0.hasPrefix(".") }.sorted() }
    }

    private func url(_ name: String) -> URL {
        root.appending(path: "Playlists/\(name)")
    }

    @Test func playlistsReachTheOtherDevice() async throws {
        try await share("abca")
        #expect(other.songs("Mine") == "abca")
        #expect(try playlistFiles == ["Mine.m3u8"])
        let text = try String(contentsOf: url("Mine.m3u8"), encoding: .utf8)
        #expect(text.contains("\n../Songs/a.mod\n"))
        // Nothing to do is nothing written.
        await other.update()
        #expect(try String(contentsOf: url("Mine.m3u8"), encoding: .utf8) == text)
    }

    @Test func editsOnBothDevicesAreMerged() async throws {
        try await share("abc")
        try mac.list("Mine").insert(try mac.files("d"))
        try mac.list("Mine").save()
        let theirs = try other.list("Mine")
        theirs.remove([theirs.entries[0].id])
        theirs.save()
        await mac.update()
        await other.update()
        await mac.update()

        #expect(mac.songs("Mine") == "bcd")
        #expect(other.songs("Mine") == "bcd")
    }

    @Test func reorderingOnBothIsReported() async throws {
        try await share("abc")
        try mac.list("Mine").move(fromOffsets: [0], toOffset: 3)
        try mac.list("Mine").save()
        try other.list("Mine").move(fromOffsets: [2], toOffset: 0)
        try other.list("Mine").save()

        #expect(await mac.update() == [])
        #expect(await other.update() == ["Mine"])
        #expect(other.songs("Mine") == "bca")
    }

    @Test func unsavedChangesStayHereAndSurviveOthers() async throws {
        try await share("abc")
        let theirs = try other.list("Mine")
        theirs.insert(try other.files("e"))
        let kept = theirs.entries[1].id
        await other.update()
        try mac.list("Mine").insert(try mac.files("d"), at: 0)
        try mac.list("Mine").save()
        await mac.update()
        await other.update()

        #expect(theirs.files.compactMap(\.moduleTitle).joined() == "dabce")
        #expect(theirs.isEdited)
        #expect(theirs.savedFiles.compactMap(\.moduleTitle).joined() == "dabc")
        #expect(theirs.entries[2].id == kept)
        await mac.update()
        #expect(mac.songs("Mine") == "dabc")
    }

    @Test func renamingInEitherPlaceWorks() async throws {
        try await share("ab")
        mac.playlists.rename(try mac.list("Mine"), to: "A/B")
        await mac.update()
        await other.update()
        #expect(try playlistFiles == ["A-B.m3u8"])
        #expect(other.songs("A/B") == "ab")

        try FileManager.default.moveItem(at: url("A-B.m3u8"), to: url("Finder.m3u8"))
        await mac.update()
        await other.update()
        #expect(mac.songs("Finder") == "ab")
        #expect(mac.playlists.playlists.count == 1)
        #expect(other.songs("Finder") == "ab")
    }

    @Test func deletingReachesTheOtherDeviceAfterAWhile() async throws {
        try await share("ab")
        let list = try mac.list("Mine")
        mac.playlists.delete(list)
        mac.sync.noteDeletion(of: list.id)
        await mac.update()
        #expect(try playlistFiles.isEmpty)

        await other.update()
        #expect(other.songs("Mine") == "ab")
        await other.update(after: 120)
        #expect(other.songs("Mine") == nil)
        #expect(try playlistFiles.isEmpty)
    }

    @Test func aChangeElsewhereWinsOverDeleting() async throws {
        try await share("ab")
        try other.list("Mine").insert(try other.files("c"))
        try other.list("Mine").save()
        await other.update()
        let list = try mac.list("Mine")
        mac.playlists.delete(list)
        mac.sync.noteDeletion(of: list.id)
        await mac.update()

        #expect(mac.songs("Mine") == "abc")
    }

    /// Losing the database must not delete the folder's playlists.
    @Test func aNewLibraryGetsThePlaylistsBack() async throws {
        try await share("ab")
        mac.playlists.delete(try mac.list("Mine"))
        await mac.update()

        #expect(mac.songs("Mine") == "ab")
        #expect(try playlistFiles == ["Mine.m3u8"])
    }

    @Test func aFolderThatIsEmptiedIsFilledAgain() async throws {
        try await share("ab")
        try mac.playlists.create(named: "Two", files: try mac.files("c"))
        await mac.update()
        try FileManager.default.removeItem(at: root.appending(path: "Playlists"))
        await mac.update()
        await mac.update(after: 120)

        #expect(mac.playlists.playlists.count == 2)
        #expect(try playlistFiles == ["Mine.m3u8", "Two.m3u8"])
    }

    @Test func conflictCopiesAreMergedAndDuplicatesAreNot() async throws {
        try await share("ab")
        let text = try String(contentsOf: url("Mine.m3u8"), encoding: .utf8)
        let added = text + "#EXTINF:-1,c\n../Songs/c.mod\n"
        try Data(added.utf8).write(to: url("Mine.sync-conflict-20261228-120000-ABC.m3u8"))
        try Data(text.utf8).write(to: url("Mine copy.m3u8"))
        await mac.update()
        await other.update()

        #expect(try playlistFiles == ["Mine copy.m3u8", "Mine.m3u8"])
        for device in [mac, other] {
            #expect(device.songs("Mine") == "abc")
            #expect(device.songs("Mine copy") == "ab")
            #expect(device.playlists.playlists.count == 2)
        }
        #expect(Set(mac.playlists.playlists.map(\.id)) == Set(other.playlists.playlists.map(\.id)))
    }

    /// A song that hasn't arrived stays in the playlist, and is recognized when
    /// it does.
    @Test func anotherPlayersPlaylistFindsItsSongs() async throws {
        try FileManager.default.createDirectory(at: root.appending(path: "Playlists"), withIntermediateDirectories: true)
        try Data("../Songs/a.mod\n../Songs/late.mod\n".utf8).write(to: url("Found.m3u"))
        await mac.update()
        let list = try mac.list("Found")
        #expect(list.files.map(\.displayName) == ["a.mod", "late.mod"])
        #expect(try playlistFiles == ["Found.m3u"])

        try Fixtures.mod(title: "z").write(to: root.appending(path: "Songs/late.mod"))
        await mac.update()
        #expect(list.files.map(\.contentHash).last == ModuleFileContents.hash(Fixtures.mod(title: "z")))
        #expect(list.files.count == 2)
    }

    @Test func aNewerFormatIsReadButNotWritten() async throws {
        try await share("ab")
        let newer = try String(contentsOf: url("Mine.m3u8"), encoding: .utf8)
            .replacing("VERSION:1", with: "VERSION:2") + "#EXTINF:-1,c\n../Songs/c.mod\n"
        try Data(newer.utf8).write(to: url("Mine.m3u8"))
        await mac.update()
        #expect(mac.songs("Mine") == "abc")

        try mac.list("Mine").insert(try mac.files("d"))
        try mac.list("Mine").save()
        await mac.update()
        await mac.update()
        #expect(mac.songs("Mine") == "abcd")
        #expect(try String(contentsOf: url("Mine.m3u8"), encoding: .utf8) == newer)
    }
}
