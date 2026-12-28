import Foundation
import OpenMPTKit
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct LoopSettingsTests {
    private static let patternSeconds = 7.68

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

    private func open(_ titles: String..., jumpsBack: Bool) async throws {
        var urls: [URL] = []
        for title in titles {
            let url = folder.appending(path: "\(title).mod")
            try Fixtures.mod(title: title, jumpsBack: jumpsBack).write(to: url)
            urls.append(url)
        }
        await player.open(urls)
        player.pause()
    }

    @Test func loopingSongsUseTheDefault() async throws {
        try await open("loops", jumpsBack: true)
        #expect(player.session.looping == .repeats(1, fadeOut: 8))
        #expect(abs(player.session.durationSeconds - (2 * Self.patternSeconds + 8)) < 0.001)

        player.defaultLoopSettings.repeats = 3
        #expect(player.session.looping == .repeats(3, fadeOut: 8))
        #expect(abs(player.session.durationSeconds - (4 * Self.patternSeconds + 8)) < 0.001)
    }

    @Test func songsThatEndPlayOnceUnlessToldOtherwise() async throws {
        try await open("ends", jumpsBack: false)
        player.defaultLoopSettings.loopsForever = true
        #expect(player.session.looping == .once)

        player.songLoopSettings = LoopSettings(repeats: 2, fadeSeconds: 0)
        #expect(player.session.looping == .repeats(2, fadeOut: 0))
        #expect(abs(player.session.durationSeconds - 3 * Self.patternSeconds) < 0.001)
    }

    @Test func aSongsOwnSettingsStayWithIt() async throws {
        try await open("one", "two", jumpsBack: true)
        player.songLoopSettings = LoopSettings(loopsForever: true)
        #expect(player.session.looping == .forever)

        player.playNext()
        #expect(player.songTitle == "two")
        #expect(player.session.looping == .repeats(1, fadeOut: 8))

        player.playPrevious()
        #expect(player.songTitle == "one")
        #expect(player.session.looping == .forever)

        player.songLoopSettings = nil
        #expect(player.session.looping == .repeats(1, fadeOut: 8))
    }

    @Test func repeatOneWinsOverTheSettings() async throws {
        try await open("loops", jumpsBack: true)
        player.setRepeatMode(.one)
        #expect(player.session.looping == .forever)
        #expect(abs(player.session.durationSeconds - Self.patternSeconds) < 0.001)
        player.setRepeatMode(.off)
        #expect(player.session.looping == .repeats(1, fadeOut: 8))
    }

    @Test func theDefaultSurvivesARelaunch() throws {
        let settings = LoopSettings(loopsForever: false, repeats: 4, fadeSeconds: 2)
        player.defaultLoopSettings = settings
        let relaunched = try QueuePlayer(container: container, defaults: defaults)
        #expect(relaunched.defaultLoopSettings == settings)
    }
}
