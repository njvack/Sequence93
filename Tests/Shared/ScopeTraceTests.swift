import CoreGraphics
import Foundation
import OpenMPTKit
import Testing
@testable import Sequence93

/// A voice at full volume that plays one sample frame per point of a
/// 100-point trace, through a 1000-frame sample without a loop.
private func voice() throws -> VoiceState {
    let frames = (0..<1000).map { UInt8($0 % 2 == 0 ? 64 : 192) }
    let renderer = Renderer(module: try Module(data: Fixtures.mod(title: "Voice", loopedSample: frames)))
    var left = [Float](repeating: 0, count: 480)
    var right = left
    _ = renderer.render(left: &left, right: &right, frameCount: 480)
    var voice = try #require(renderer.state.voices.first)
    voice.frequency = 100 / ScopeTrace.seconds
    voice.finalVolume = 16384
    voice.position = 0
    voice.flags.subtract([.loop, .sustainLoop, .pingPongLoop, .backwards])
    return voice
}

/// Never crosses zero, so the trace starts at the voice's position.
private let ramp = (0..<1000).map { Float($0 + 1) / 1000 }

private func trace(_ voices: [VoiceState], _ waveform: [Float] = ramp, channel: Int = 0) -> ScopeTrace {
    ScopeTrace(channel: channel, voices: voices, waveforms: [1: waveform], pointCount: 100)
}

@MainActor
struct ScopeTraceTests {
    @Test func readsOnFromTheVoicePosition() throws {
        var voice = try voice()
        voice.position = 200.5
        #expect(trace([voice]).values == Array(ramp[200..<300]))
    }

    @Test func isFlatAfterTheSampleEnds() throws {
        var voice = try voice()
        voice.position = 950.5
        let values = trace([voice]).values
        #expect(values[49] == ramp[999])
        #expect(values[50...].allSatisfy { $0 == 0 })
    }

    @Test func loopsJumpBackToTheirStart() throws {
        var voice = try voice()
        voice.flags.insert(.loop)
        voice.loopStart = 100
        voice.loopEnd = 130
        voice.position = 110.5
        let values = trace([voice]).values
        #expect(values[19] == ramp[129])
        #expect(values[20] == ramp[100])
        #expect(values[50] == ramp[100])
    }

    @Test func pingPongLoopsTurnAround() throws {
        var voice = try voice()
        voice.flags.formUnion([.loop, .pingPongLoop])
        voice.loopStart = 100
        voice.loopEnd = 130
        voice.position = 120.5
        let forwards = trace([voice]).values
        #expect(forwards[9] == ramp[129])
        #expect(forwards[10] == ramp[129])
        #expect(forwards[11] == ramp[128])

        voice.flags.insert(.backwards)
        let backwards = trace([voice]).values
        #expect(backwards[1] == ramp[119])
        #expect(backwards[20] == ramp[100])
        #expect(backwards[22] == ramp[101])
    }

    @Test func steadyNotesStandStill() throws {
        let sine = (0..<1000).map { Float(sin(2 * .pi * Double($0) / 40)) }
        var voice = try voice()
        voice.position = 13.5
        let first = trace([voice], sine).values
        voice.position = 230.5
        let later = trace([voice], sine).values
        #expect(first[0] > 0 && first[0] < 0.2)
        #expect(zip(first, later).allSatisfy { abs($0 - $1) < 0.001 })
    }

    @Test func addsUpOnlyThisChannelsAudibleVoices() throws {
        let voice = try voice()
        var background = voice
        background.flags.insert(.background)
        var muted = voice
        muted.flags.insert(.muted)
        var other = voice
        other.channel = 1
        #expect(trace([voice, background, muted, other]).values == ramp[..<100].map { $0 * 2 })
        #expect(trace([voice], channel: 2).values == [Float](repeating: 0, count: 100))
    }

    @Test func pointsFillTheRectangle() throws {
        let points = trace([try voice()], [Float](repeating: 5, count: 1000)).points(in: CGRect(x: 10, y: 20, width: 99, height: 30))
        #expect(points.first == CGPoint(x: 10, y: 20))
        #expect(points.last == CGPoint(x: 109, y: 20))
    }
}
