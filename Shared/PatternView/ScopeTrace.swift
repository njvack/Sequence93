import CoreGraphics
import Foundation
import OpenMPTKit

/// The wave one channel is playing, for an oscilloscope.
///
/// The player only has the mixed output, so this reads the channel's samples
/// from where its voices are, at the speed and volume they play. Filters and
/// AdLib voices aren't in it.
nonisolated struct ScopeTrace: Equatable {
    /// How much sound fits across the scope.
    static let seconds = 0.02

    /// Left to right, about -1...1. Several loud voices can go beyond that.
    let values: [Float]

    /// - Parameter waveforms: By 1-based sample number.
    init(channel: Int, voices: [VoiceState], waveforms: [Int: [Float]], pointCount: Int) {
        // Twice what's shown, to have room to look for the trigger.
        var sound = [Float](repeating: 0, count: pointCount * 2)
        for voice in voices where voice.channel == channel {
            guard voice.isActive, !voice.flags.contains(.muted), voice.finalVolume > 0, voice.frequency > 0,
                  let sample = voice.sample, let waveform = waveforms[sample] else {
                continue
            }
            // Loudness isn't linear in volume; this keeps quiet notes visible.
            let gain = (Float(voice.finalVolume) / 16384).squareRoot()
            let step = voice.frequency * Self.seconds / Double(pointCount)
            for index in sound.indices {
                let position = Self.position(of: voice, after: Double(index) * step)
                if position >= 0, position < Double(waveform.count) {
                    sound[index] += waveform[Int(position)] * gain
                }
            }
        }
        let start = Self.trigger(in: sound, limit: pointCount)
        values = Array(sound[start..<start + pointCount])
    }

    /// The trace in `rect`, in a flipped view.
    func points(in rect: CGRect) -> [CGPoint] {
        let step = rect.width / CGFloat(max(values.count - 1, 1))
        return values.enumerated().map { index, value in
            CGPoint(
                x: rect.minX + CGFloat(index) * step,
                y: rect.midY - CGFloat(min(max(value, -1), 1)) * rect.height / 2
            )
        }
    }
}

// MARK: - Private

private nonisolated extension ScopeTrace {
    /// Where the voice will be in its sample after it plays `distance` more
    /// frames. Outside the sample once the sample has ended.
    static func position(of voice: VoiceState, after distance: Double) -> Double {
        let isBackwards = voice.flags.contains(.backwards)
        let isPingPong = voice.flags.contains(.pingPongLoop)
        let loopStart = Double(voice.loopStart)
        let loopLength = Double(voice.loopEnd) - loopStart
        guard voice.flags.contains(.loop) || voice.flags.contains(.sustainLoop),
              loopStart >= 0, loopLength > 0, isPingPong || !isBackwards else {
            return voice.position + (isBackwards ? -distance : distance)
        }
        // A ping-pong loop is one of twice the length whose second half
        // runs backwards.
        let entry = voice.position - loopStart
        let offset = (isBackwards ? 2 * loopLength - entry : entry) + distance
        guard offset >= 0 else {
            return loopStart + offset
        }
        let wrapped = offset.truncatingRemainder(dividingBy: isPingPong ? 2 * loopLength : loopLength)
        return loopStart + (wrapped < loopLength ? wrapped : 2 * loopLength - wrapped)
    }

    /// Where the wave first rises through zero, so a steady note stands still
    /// instead of jumping from frame to frame.
    static func trigger(in sound: [Float], limit: Int) -> Int {
        (1..<max(limit, 1)).first { sound[$0 - 1] <= 0 && sound[$0] > 0 } ?? 0
    }
}
