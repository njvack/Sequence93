import Foundation
import SwiftData
import Testing
@testable import Sequence93

/// These load real (tiny) modules but never check that audio is running,
/// because CI machines may not have an output device.
@MainActor
struct QueuePlayerTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let player: QueuePlayer
    private let folder: URL

    init() throws {
        container = try Fixtures.container()
        player = try QueuePlayer(container: container, defaults: defaults)
        player.session.volume = 0
        folder = try Fixtures.folder()
    }

    private func write(_ data: Data, as name: String) throws -> URL {
        let url = folder.appending(path: name)
        try data.write(to: url)
        return url
    }

    private func writeModule(_ title: String) throws -> URL {
        try write(Fixtures.mod(title: title), as: "\(title).mod")
    }

    private func copies() throws -> [TrackerFileData] {
        try container.mainContext.fetch(FetchDescriptor<TrackerFileData>())
    }

    /// Makes the library as it was before it kept copies.
    private func removeCopies() throws {
        try copies().forEach(container.mainContext.delete)
        try container.mainContext.save()
    }

    private var titles: [String?] {
        player.playlists.queue.entries.map { $0.trackerFile?.moduleTitle }
    }

    @Test func openingAppendsAndLoadsTheFirst() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])
        player.pause()

        #expect(titles == ["one", "two"])
        #expect(player.songTitle == "one")
        #expect(player.order.current?.id == player.playlists.queue.entries.first?.id)
    }

    @Test func openingTheSameFileTwiceSharesOneRecord() async throws {
        let url = try writeModule("one")
        await player.open([url])
        await player.open([url])

        #expect(titles == ["one", "one"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFile>()) == 1)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFileLocal>()) == 1)
    }

    @Test func untitledModulesUseTheFileName() async throws {
        await player.open([try write(Fixtures.mod(title: ""), as: "quiet.mod")])
        #expect(player.songTitle == "quiet.mod")
    }

    @Test func foldersAddTheirModulesInNameOrder() async throws {
        _ = try writeModule("song 10")
        _ = try writeModule("song 2")
        _ = try write(Data("hello".utf8), as: "readme.txt")

        await player.open([folder])

        #expect(titles == ["song 2", "song 10"])
        #expect(player.error == nil)
    }

    @Test func aBrokenModuleIsReportedAndTheRestAreAdded() async throws {
        let broken = try write(Data("not a tracker module".utf8), as: "broken.mod")

        await player.open([broken, try writeModule("fine")])

        #expect(titles == ["fine"])
        guard case .loadFailed(let url, _) = player.error else {
            Issue.record("expected .loadFailed, got \(String(describing: player.error))")
            return
        }
        #expect(url.lastPathComponent == "broken.mod")
    }

    @Test func openingOnlyUnsupportedFilesIsAnError() async throws {
        await player.open([try write(Data("hello".utf8), as: "notes.txt")])
        guard case .unsupportedFile = player.error else {
            Issue.record("expected .unsupportedFile, got \(String(describing: player.error))")
            return
        }
        #expect(player.playlists.queue.entries.isEmpty)
    }

    @Test func finishingASongMovesOnAndStopsAfterTheLast() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "two")

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "two")
        #expect(!player.session.isPlaying)
    }

    @Test func missingFilesAreSkippedAndMarked() async throws {
        let gone = try writeModule("gone")
        await player.open([try writeModule("one"), gone, try writeModule("three")])
        try removeCopies()
        try FileManager.default.removeItem(at: gone)

        player.playNext()

        #expect(player.songTitle == "three")
        let file = try #require(player.playlists.queue.entries[1].trackerFile)
        #expect(player.missingFiles == [file.contentHash])
        #expect(player.error == nil)
    }

    @Test func songsPlayAfterTheirFilesAreDeleted() async throws {
        let two = try writeModule("two")
        await player.open([try writeModule("one"), two])
        try FileManager.default.removeItem(at: two)

        player.playNext()

        #expect(player.songTitle == "two")
        #expect(player.missingFiles.isEmpty)
    }

    @Test func showingADeletedFileInFinderDoesNotMarkTheSongMissing() async throws {
        let one = try writeModule("one")
        await player.open([one])
        try FileManager.default.removeItem(at: one)

        player.showInFinder(try #require(player.currentFile))

        #expect(player.error != nil)
        #expect(player.missingFiles.isEmpty)
    }

    /// Songs added before the library kept copies are copied in. One that
    /// can't be found keeps its place, and is copied when it's added again.
    @Test func olderSongsAreCopiedInAndMissingOnesAreKept() async throws {
        let one = try writeModule("one")
        let gone = try writeModule("gone")
        await player.open([one, gone])
        let list = try player.playlists.create(named: "Mine", files: player.playlists.queue.files)
        try removeCopies()
        try FileManager.default.removeItem(at: gone)

        await player.copyOriginals()

        let files = player.playlists.queue.files
        #expect(files.map(\.moduleTitle) == ["one", "gone"])
        #expect(list.files.map(\.moduleTitle) == ["one", "gone"])
        #expect(player.missingFiles == [files[1].contentHash])
        #expect(try copies().map(\.contentHash) == [files[0].contentHash])
        #expect(try copies().first?.data == Fixtures.mod(title: "one"))
        #expect(files.map(player.hasCopy(of:)) == [true, false])

        await player.open([try writeModule("gone")])
        #expect(player.missingFiles.isEmpty)
        #expect(try copies().count == 2)
        #expect(titles == ["one", "gone", "gone"])
    }

    @Test func copyingCanBeTurnedOffWithoutLosingCopies() async throws {
        await player.open([try writeModule("one")])
        player.isCopyingSongs = false
        await player.open([try writeModule("two")])
        await player.copyOriginals()
        player.playNext()

        #expect(player.songTitle == "two")
        #expect(player.playlists.queue.files.map(player.hasCopy(of:)) == [true, false])
        #expect(try copies().count == 1)

        let relaunched = try QueuePlayer(container: container, defaults: defaults)
        #expect(!relaunched.isCopyingSongs)
        #expect(relaunched.playlists.queue.files.map(relaunched.hasCopy(of:)) == [true, false])
    }

    /// Clearing must never delete the only copy of a song.
    @Test func clearingKeepsSongsWhoseFilesAreGoneOrChanged() async throws {
        let gone = try writeModule("gone")
        let changed = try writeModule("changed")
        await player.open([try writeModule("one"), gone, changed])
        try FileManager.default.removeItem(at: gone)
        let handle = try FileHandle(forWritingTo: changed)
        try handle.write(contentsOf: Fixtures.mod(title: "different"))
        try handle.close()
        player.isCopyingSongs = false
        let size = Fixtures.mod(title: "one").count
        #expect(player.copiedBytes == 3 * size)

        #expect(await player.clearCopies() == 2)

        let files = player.playlists.queue.files
        #expect(files.map(player.hasCopy(of:)) == [false, true, true])
        #expect(try copies().count == 2)
        #expect(player.copiedBytes == 2 * size)
        player.playNext()
        #expect(player.songTitle == "gone")
        player.playNext()
        #expect(player.songTitle == "changed")
        player.play(try #require(player.playlists.queue.entries.first), in: player.playlists.queue)
        #expect(player.songTitle == "one")

        let relaunched = try QueuePlayer(container: container, defaults: defaults)
        #expect(relaunched.copiedBytes == nil)
        await relaunched.measureCopies()
        #expect(relaunched.copiedBytes == 2 * size)
    }

    @Test func clearingStopsIfCopyingIsOn() async throws {
        await player.open([try writeModule("one")])
        #expect(await player.clearCopies() == nil)
        #expect(player.copiedSongCount == 1)
    }

    @Test func aFileThatHasChangedIsNotCopiedAsTheOldSong() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])
        try removeCopies()
        // Overwritten in place, so that the bookmark still finds it.
        let handle = try FileHandle(forWritingTo: folder.appending(path: "two.mod"))
        try handle.write(contentsOf: Fixtures.mod(title: "changed"))
        try handle.close()

        await player.copyOriginals()
        player.playNext()

        #expect(player.songTitle == "changed")
        #expect(try copies().map(\.contentHash) == [player.playlists.queue.files[0].contentHash])
    }

    @Test func addingToAPlaylistDoesNotStartIt() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one")], to: list)

        #expect(list.files.map(\.moduleTitle) == ["one"])
        #expect(player.session.info == nil)
        #expect(player.playlists.queue.entries.isEmpty)
    }

    @Test func openingGoesToTheQueueAndShowsIt() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.open([try writeModule("one")])

        #expect(titles == ["one"])
        #expect(list.entries.isEmpty)
        #expect(player.playlists.shown === player.playlists.queue)
    }

    @Test func aPlaylistCarriesOnWhileAnotherListIsShown() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one"), try writeModule("two")], to: list)
        player.play(list)
        player.playlists.shown = player.playlists.queue

        player.playerSessionDidFinishSong(player.session)

        #expect(player.songTitle == "two")
        #expect(player.order.list === list)
    }

    @Test func deletingThePlayingPlaylistKeepsTheSongButStopsAfterIt() async throws {
        await player.open([try writeModule("queued")])
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one"), try writeModule("two")], to: list)
        player.play(list)

        player.playlists.delete(list)
        #expect(player.songTitle == "one")
        #expect(!player.order.hasNext)

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "one")
        #expect(!player.session.isPlaying)
    }

    @Test func exportsSongsAndReportsMissingFiles() async throws {
        let gone = try writeModule("gone")
        let one = try writeModule("one")
        await player.open([one, gone])
        try FileManager.default.removeItem(at: gone)
        let url = folder.appending(path: "mine.m3u")

        player.export(player.playlists.queue, to: url)

        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines.first == "#EXTM3U")
        #expect(lines[1] == "#EXTINF:-1,one")
        #expect(lines[2].hasSuffix("/one.mod"))
        guard case .exportIncomplete(let names) = player.error else {
            Issue.record("expected .exportIncomplete, got \(String(describing: player.error))")
            return
        }
        #expect(names == ["gone.mod"])
    }

    @Test func hashIsStable() {
        #expect(ModuleFileContents.hash(Data("abc".utf8))
            == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
