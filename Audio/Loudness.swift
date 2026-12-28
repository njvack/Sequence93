import Foundation
import OpenMPTKit

/// How loud a song is, and what to do about it.
nonisolated struct Loudness: Hashable, Sendable {
    /// In LUFS. `LoudnessMeter.silence` for a song with nothing to hear.
    let integrated: Double
    /// The highest sample, where 1 is full scale.
    let peak: Double

    /// What songs are brought to, the same as ReplayGain 2.
    private static let target = -18.0
    private static let maxBoost = 12.0
    /// Songs that never end are measured this far.
    private static let maxSeconds = 600
    private static let framesPerRender = 4096

    /// Decibels to add so that this song is about as loud as others. Boosts
    /// stop where the loudest sample would clip.
    var levelingGain: Double {
        let gain = Self.target - integrated
        guard gain > 0, peak > 0 else {
            return min(gain, 0)
        }
        let headroom = max(0, -20 * log10(peak))
        return min(gain, headroom, Self.maxBoost)
    }

    /// Plays the file's main song through once, silently, as fast as it can.
    /// That's about a quarter of a second, so it's off the main actor.
    @concurrent
    static func measure(_ url: URL) async throws -> Loudness {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let renderer = Renderer(module: try Module(data: try Data(contentsOf: url)), sampleRate: LoudnessMeter.sampleRate)
        var meter = LoudnessMeter()
        var left = [Float](repeating: 0, count: framesPerRender)
        var right = left
        var remaining = maxSeconds * LoudnessMeter.sampleRate
        while remaining > 0 {
            let count = left.withUnsafeMutableBufferPointer { left in
                right.withUnsafeMutableBufferPointer { right in
                    guard let left = left.baseAddress, let right = right.baseAddress else {
                        return 0
                    }
                    return renderer.render(left: left, right: right, frameCount: framesPerRender)
                }
            }
            guard count > 0 else {
                break
            }
            for frame in 0..<count {
                meter.add(left: left[frame], right: right[frame])
            }
            remaining -= count
        }
        return Loudness(integrated: meter.loudness ?? LoudnessMeter.silence, peak: Double(meter.peak))
    }
}
