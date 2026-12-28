import OpenMPTKit

/// Where one voice is in the sample it plays.
nonisolated struct SampleMarker: Equatable {
    enum Place: Equatable {
        /// Fractions of the sample's length.
        case line(Double)
        case region(Range<Double>)
    }

    /// Loops shorter than this go around too fast to follow by eye.
    private static let shortestVisibleLoop = 1.0 / 15

    /// 0-based.
    let channel: Int
    let place: Place
    let opacity: Double

    /// `nil` if the voice can't be heard, or isn't playing a sample.
    /// With `reduceMotion`, marks the whole sample instead of moving.
    init?(voice: VoiceState, reduceMotion: Bool) {
        guard voice.isActive, !voice.flags.contains(.muted), !voice.flags.contains(.opl),
              voice.finalVolume > 0, voice.sampleLength > 0,
              let channel = voice.channel else {
            return nil
        }
        self.channel = channel

        // Loudness isn't linear in volume; this keeps quiet notes visible.
        let volume = (Double(voice.finalVolume) / 16384).squareRoot()
        let opacity = 0.35 + 0.65 * min(volume, 1)
        self.opacity = voice.flags.contains(.background) ? opacity / 2 : opacity

        let length = Double(voice.sampleLength)
        if reduceMotion {
            place = .region(0..<1)
        } else if Self.isInFastLoop(voice) {
            place = .region(Double(voice.loopStart) / length..<min(Double(voice.loopEnd) / length, 1))
        } else {
            place = .line(min(max(voice.position / length, 0), 1))
        }
    }

    private static func isInFastLoop(_ voice: VoiceState) -> Bool {
        guard voice.flags.contains(.loop) || voice.flags.contains(.sustainLoop),
              voice.loopStart >= 0, voice.loopStart < voice.loopEnd, voice.loopStart < voice.sampleLength,
              voice.position >= Double(voice.loopStart), voice.frequency > 0 else {
            return false
        }
        return Double(voice.loopEnd - voice.loopStart) / voice.frequency < shortestVisibleLoop
    }
}
