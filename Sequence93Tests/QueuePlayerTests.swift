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

    private var titles: [String?] {
        player.queue.entries.map { $0.trackerFile?.moduleTitle }
    }

    @Test func openingAppendsAndLoadsTheFirst() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])
        player.pause()

        #expect(titles == ["one", "two"])
        #expect(player.songTitle == "one")
        #expect(player.queue.current?.id == player.queue.entries.first?.id)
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
        #expect(player.queue.entries.isEmpty)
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
        try FileManager.default.removeItem(at: gone)

        player.playNext()

        #expect(player.songTitle == "three")
        let file = try #require(player.queue.entries[1].trackerFile)
        #expect(player.missingFiles == [file.contentHash])
        #expect(player.error == nil)
    }

    @Test func hashIsStable() {
        #expect(ModuleFileContents.hash(Data("abc".utf8))
            == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
