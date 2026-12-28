import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct LoudnessTests {
    /// The standard's own check: a full-scale 997 Hz sine in one channel is
    /// -3.01 LUFS.
    @Test func theMeterMatchesTheStandard() throws {
        #expect(abs(try #require(meter(amplitude: 1).loudness) + 3.01) < 0.05)
        #expect(abs(try #require(meter(amplitude: 0.1).loudness) + 23.01) < 0.05)
    }

    @Test func silenceDoesNotCount() throws {
        #expect(meter(amplitude: 0).loudness == nil)
        let padded = meter(amplitude: 1, thenSilentSeconds: 5)
        #expect(abs(try #require(padded.loudness) + 3.01) < 0.5)
    }

    @Test func gainBringsSongsToTheTarget() {
        #expect(Loudness(integrated: -10, peak: 1).levelingGain == -8)
        #expect(Loudness(integrated: -23, peak: 0.1).levelingGain == 5)
    }

    @Test func boostsAreLimited() {
        // 6 dB of room before it clips.
        #expect(abs(Loudness(integrated: -30, peak: 0.5).levelingGain - 6.02) < 0.01)
        #expect(Loudness(integrated: -60, peak: 0.001).levelingGain == 12)
        #expect(Loudness(integrated: -20, peak: 1.5).levelingGain == 0)
        #expect(Loudness(integrated: LoudnessMeter.silence, peak: 0).levelingGain == 0)
    }

    @Test func queuedSongsAreMeasuredAndLeveled() async throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        let player = try QueuePlayer(container: container, defaults: defaults)
        player.session.volume = 0
        let folder = try Fixtures.folder()
        let square = [UInt8](repeating: 127, count: 32) + [UInt8](repeating: 129, count: 32)
        var urls: [URL] = []
        for title in ["loud", "other"] {
            let url = folder.appending(path: "\(title).mod")
            try Fixtures.mod(title: title, loopedSample: square).write(to: url)
            urls.append(url)
        }
        await player.open(urls)
        player.pause()
        await player.loudnessTask?.value

        #expect(player.playlists.queue.entries.allSatisfy { $0.trackerFile?.loudness != nil })
        let leveling = try #require(player.currentFile?.loudness?.levelingGain)
        #expect(leveling != 0)
        #expect(player.session.gain == leveling)

        player.songVolumeOffset = 3
        #expect(player.session.gain == leveling + 3)
        player.isLevelingVolume = false
        #expect(player.session.gain == 3)

        player.playNext()
        #expect(player.session.gain == 0)

        let relaunched = try QueuePlayer(container: container, defaults: defaults)
        #expect(!relaunched.isLevelingVolume)
    }

    private func meter(amplitude: Double, thenSilentSeconds silentSeconds: Int = 0) -> LoudnessMeter {
        var meter = LoudnessMeter()
        let rate = LoudnessMeter.sampleRate
        for frame in 0..<(3 * rate) {
            let phase = 2 * Double.pi * 997 * Double(frame) / Double(rate)
            meter.add(left: Float(amplitude * sin(phase)), right: 0)
        }
        for _ in 0..<(silentSeconds * rate) {
            meter.add(left: 0, right: 0)
        }
        return meter
    }
}
