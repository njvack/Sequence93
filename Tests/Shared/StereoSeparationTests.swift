import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct StereoSeparationTests {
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

    private func open(_ titles: String...) async throws {
        var urls: [URL] = []
        for title in titles {
            let url = folder.appending(path: "\(title).mod")
            try Fixtures.mod(title: title).write(to: url)
            urls.append(url)
        }
        await player.open(urls)
        player.pause()
    }

    @Test func songsUseTheDefault() async throws {
        try await open("one")
        #expect(player.session.stereoSeparation == StereoSeparation.standard)
        player.defaultStereoSeparation = 50
        #expect(player.session.stereoSeparation == 50)
    }

    @Test func aSongsOwnSeparationStaysWithIt() async throws {
        try await open("one", "two")
        player.songStereoSeparation = 100
        #expect(player.session.stereoSeparation == 100)
        player.defaultStereoSeparation = 50
        #expect(player.session.stereoSeparation == 100)

        player.playNext()
        #expect(player.songTitle == "two")
        #expect(player.session.stereoSeparation == 50)

        player.playPrevious()
        #expect(player.songTitle == "one")
        #expect(player.session.stereoSeparation == 100)

        player.songStereoSeparation = nil
        #expect(player.session.stereoSeparation == 50)
    }

    /// 0 is a real choice, not a missing one.
    @Test func theDefaultSurvivesARelaunch() throws {
        player.defaultStereoSeparation = 0
        let relaunched = try QueuePlayer(container: container, defaults: defaults)
        #expect(relaunched.defaultStereoSeparation == 0)
        #expect(relaunched.session.stereoSeparation == 0)
    }
}
