import Foundation
import OpenMPTKit

/// What a voice would look like in the registers of the GF1, the chip on the
/// Gravis Ultrasound.
///
/// Most DOS sound cards had no registers for sample voices: the tracker mixed
/// them and sent the card the result. The Ultrasound mixed up to 32 itself. As
/// with `PaulaRegisters`, these are worked out from libopenmpt's voice state.
nonisolated struct UltrasoundRegisters: Equatable {
    static let voiceCount = 32

    /// Register 0: how to play. Bits 0 and 1 are stopped, 2 is 16-bit, 3 is
    /// loop, 4 is ping-pong, 6 is backwards.
    let control: UInt8
    /// Register 1: sample frames per output frame, times 1024.
    let frequency: UInt16
    /// Registers 2 to 5, in frames from the start of the sample. Without a
    /// loop, the whole sample.
    let start: Int
    let end: Int
    /// Registers A and B: the play position.
    let current: Int
    /// Register 9: volume, as a 4-bit exponent and an 8-bit mantissa in the
    /// top 12 bits.
    let volume: UInt16
    /// Register C: 0 is left, 15 is right.
    let pan: Int

    /// The more voices the chip plays, the slower it runs: 44.1 kHz for 14
    /// or fewer, down to 19.3 kHz for 32.
    static func outputRate(voiceCount: Int) -> Double {
        44_100 * 14 / Double(min(max(voiceCount, 14), Self.voiceCount))
    }

    /// `nil` if nothing is playing, or an AdLib chip is playing it.
    init?(voice: VoiceState, outputRate: Double) {
        guard voice.isActive, !voice.flags.contains(.opl) else {
            return nil
        }
        let loops = voice.flags.contains(.loop) || voice.flags.contains(.sustainLoop)
        var control: UInt8 = 0
        if voice.flags.contains(.sixteenBit) { control |= 0x04 }
        if loops { control |= 0x08 }
        if voice.flags.contains(.pingPongLoop) { control |= 0x10 }
        if voice.flags.contains(.backwards) { control |= 0x40 }
        self.control = control
        // The chip ignores the lowest bit.
        frequency = UInt16(min(max(voice.frequency / outputRate * 512, 0), 0x7FFF)) << 1
        start = loops ? voice.loopStart : 0
        end = loops ? voice.loopEnd : voice.sampleLength
        current = max(0, Int(voice.position))
        volume = Self.volumeRegister(Double(voice.finalVolume) / 16384)
        pan = min(max(voice.finalPanning, 0), 256) * 15 / 256
    }

    /// The register value for a linear volume, 0...1.
    static func volumeRegister(_ volume: Double) -> UInt16 {
        let level = min(max(volume, 0), 1) * 65535
        guard level >= 1 else {
            return 0
        }
        let exponent = Int(log2(level))
        let mantissa = min(Int((level / Double(1 << exponent) - 1) * 256), 255)
        return UInt16(exponent << 12 | mantissa << 4)
    }
}
