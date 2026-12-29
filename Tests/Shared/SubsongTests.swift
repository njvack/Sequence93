import Foundation
import OpenMPTKit
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct SubsongTests {
    private static let patternSeconds = 7.68
    private static let looping = 1
    private static let jingle = 2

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

    private func open(_ modules: [(name: String, data: Data)]) async throws {
        var urls: [URL] = []
        for module in modules {
            let url = folder.appending(path: "\(module.name).mod")
            try module.data.write(to: url)
            urls.append(url)
        }
        await player.open(urls)
        player.pause()
    }

    @Test func mostFilesHaveOneSubsong() async throws {
        try await open([("one", Fixtures.mod(title: "one"))])
        #expect(player.session.subsongs.count == 1)
        player.selectSubsong(1)
        #expect(player.session.subsongIndex == 0)
    }

    @Test func theMainSongIsTheDefault() async throws {
        try await open([("game", Fixtures.modWithSubsongs(title: "game"))])
        #expect(player.session.subsongs.count == 3)
        #expect(player.session.subsongs.allSatisfy { abs(($0.durationSeconds ?? 0) - Self.patternSeconds) < 0.001 })
        #expect(player.session.subsongIndex == 0)
        #expect(player.songTitle == "game")
    }

    @Test func choosingASubsongMovesEverythingToIt() async throws {
        try await open([("game", Fixtures.modWithSubsongs(title: "game"))])
        player.selectSubsong(Self.looping)

        #expect(player.session.subsongIndex == Self.looping)
        #expect(player.session.orderIndex == 1)
        #expect(player.session.patternIndex == 1)
        #expect(player.session.timeline?.rows.allSatisfy { $0.order == 1 } == true)
        #expect(player.songTitle == "game – Subsong 2")
        #expect(!player.session.isPlaying)

        // Its own order is the only one there is to go to.
        player.goToNextOrder()
        #expect(player.session.orderIndex == 1)
    }

    @Test func loopSettingsAreSharedByTheFilesSubsongs() async throws {
        try await open([("game", Fixtures.modWithSubsongs(title: "game"))])
        player.songLoopSettings = LoopSettings(repeats: 2, fadeSeconds: 0)
        player.selectSubsong(Self.looping)
        #expect(player.session.looping == .repeats(2, fadeOut: 0))
        #expect(abs(player.session.durationSeconds - 3 * Self.patternSeconds) < 0.001)

        // This one runs into the main song, so there's nothing to repeat.
        player.selectSubsong(Self.jingle)
        #expect(abs(player.session.durationSeconds - Self.patternSeconds) < 0.001)
    }

    @Test func repeatOneReplaysASubsongThatCannotLoop() async throws {
        let game = Fixtures.modWithSubsongs(title: "game")
        try await open([("game", game), ("next", Fixtures.mod(title: "next"))])
        player.selectSubsong(Self.jingle)

        player.setRepeatMode(.one)
        player.playerSessionDidFinishSong(player.session)
        #expect(player.session.subsongIndex == Self.jingle)
        #expect(player.songTitle == "game – Subsong 3")

        player.setRepeatMode(.off)
        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "next")
        #expect(player.session.subsongIndex == 0)
    }

    @Test func thePositionIncludesTheSubsong() async throws {
        try await open([("game", Fixtures.modWithSubsongs(title: "game"))])
        player.selectSubsong(Self.looping)
        player.saveLastPosition()
        let local = try #require(try container.mainContext.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.lastPlayedSubsong == Self.looping)
        #expect(local.lastPlayedOrder == 1)
    }
}

private extension Fixtures {
    /// Three one-pattern subsongs. The first two loop. The third runs off the
    /// end of the order list, which leads back to the first.
    static func modWithSubsongs(title: String) -> Data {
        let lengthOffset = 950
        let ordersOffset = 952
        var data = mod(title: title, jumpsBack: true)
        data[lengthOffset] = 3
        data[ordersOffset + 1] = 1
        data[ordersOffset + 2] = 2
        var loopingPattern = Data(count: 64 * 4 * 4)
        loopingPattern[63 * 4 * 4 + 2] = 0x0B  // position jump to order 1
        loopingPattern[63 * 4 * 4 + 3] = 1
        return data + loopingPattern + Data(count: 64 * 4 * 4)
    }
}
