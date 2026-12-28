import Foundation
import OpenMPTKit
import Testing
@testable import Sequence93

private func sample(_ frames: [Float], rate: Double = 8363, loop: Range<Int>? = nil) -> SampleData {
    SampleData(
        channels: [frames], bitDepth: 8, middleCRate: rate,
        loop: loop.map { SampleData.Loop(frames: $0, isPingPong: false) }
    )
}

private func sine(hertz: Double, rate: Double = 8363, count: Int = 4096) -> [Float] {
    (0..<count).map { Float(sin(2 * .pi * hertz * Double($0) / rate)) }
}

private func brightestRow(_ spectrogram: Spectrogram, column: Int) -> Int? {
    (0..<Spectrogram.rows).max {
        spectrogram.values[$0 * Spectrogram.columns + column] < spectrogram.values[$1 * Spectrogram.columns + column]
    }
}

@MainActor
struct SamplePictureTests {
    // MARK: - Spectrogram

    @Test func higherNotesAreHigherUp() throws {
        let low = try #require(Spectrogram(sample(sine(hertz: 300))))
        let high = try #require(Spectrogram(sample(sine(hertz: 3000))))
        let lowRow = try #require(brightestRow(low, column: 128))
        let highRow = try #require(brightestRow(high, column: 128))
        #expect(highRow < lowRow)  // Row 0 is the top.
        // Height goes with the square root of frequency.
        let expected = (1 - (3000 / (8363.0 / 2)).squareRoot()) * Double(Spectrogram.rows - 1)
        #expect(abs(Double(highRow) - expected) <= 1)
    }

    @Test func timeRunsLeftToRight() throws {
        let silence = [Float](repeating: 0, count: 4096)
        let picture = try #require(Spectrogram(sample(silence + sine(hertz: 1000))))
        let row = try #require(brightestRow(picture, column: 192))
        #expect(picture.values[row * Spectrogram.columns + 64] == 0)
        #expect(picture.values[row * Spectrogram.columns + 192] > 200)
    }

    @Test func silenceIsDark() throws {
        let picture = try #require(Spectrogram(sample([Float](repeating: 0, count: 4096))))
        #expect(picture.values.count == Spectrogram.rows * Spectrogram.columns)
        #expect(picture.values.allSatisfy { $0 == 0 })
    }

    // MARK: - Picture

    @Test func shortSamplesShowTheirWaveform() {
        let picture = SamplePicture(sample([1, 1, -1, -1], loop: 1..<3))
        #expect(picture.content == .waveform([1, 1, -1, -1]))
        #expect(picture.loop == 0.25..<0.75)
    }

    @Test func onlySamplesWithAWaveformHavePictures() async throws {
        let info = try ModuleInfo(data: Fixtures.mod(title: "One", loopedSample: [64, 64, 192, 192]))
        let pictures = await SamplePicture.all(in: info)
        #expect(Set(pictures.keys) == [1])
    }

    // MARK: - Markers

    /// The first voice shortly after the song starts.
    private func voice(sampleLength: Int) throws -> VoiceState {
        let frames = (0..<sampleLength).map { UInt8($0 % 2 == 0 ? 64 : 192) }
        let renderer = Renderer(module: try Module(data: Fixtures.mod(title: "Voice", loopedSample: frames)))
        var left = [Float](repeating: 0, count: 480)
        var right = left
        _ = renderer.render(left: &left, right: &right, frameCount: 480)
        return try #require(renderer.state.voices.first)
    }

    @Test func aLineMarksThePosition() throws {
        var voice = try voice(sampleLength: 8000)
        voice.position = 2000
        let marker = try #require(SampleMarker(voice: voice, reduceMotion: false))
        #expect(marker.channel == 0)
        #expect(marker.place == .line(0.25))
        #expect(SampleMarker(voice: voice, reduceMotion: true)?.place == .region(0..<1))
    }

    @Test func fastLoopsLightUpOnceReached() throws {
        #expect(SampleMarker(voice: try voice(sampleLength: 32), reduceMotion: false)?.place == .region(0..<1))

        var voice = try voice(sampleLength: 8000)
        voice.loopStart = 6000
        voice.loopEnd = 6040
        voice.position = 4000
        #expect(SampleMarker(voice: voice, reduceMotion: false)?.place == .line(0.5))
        voice.position = 6010
        #expect(SampleMarker(voice: voice, reduceMotion: false)?.place == .region(0.75..<0.755))
    }

    @Test func quietAndBackgroundVoicesAreFainter() throws {
        var voice = try voice(sampleLength: 8000)
        let normal = try #require(SampleMarker(voice: voice, reduceMotion: false))
        voice.flags.insert(.background)
        let background = try #require(SampleMarker(voice: voice, reduceMotion: false))
        #expect(background.opacity < normal.opacity)

        voice.finalVolume = 0
        #expect(SampleMarker(voice: voice, reduceMotion: false) == nil)
    }

    @Test func mutedVoicesHaveNoMarker() throws {
        var voice = try voice(sampleLength: 8000)
        voice.flags.insert(.muted)
        #expect(SampleMarker(voice: voice, reduceMotion: false) == nil)
    }
}
