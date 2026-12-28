import Foundation
import OpenMPTKit

/// The text of the player state window's table, for one song.
nonisolated struct VoiceTable {
    /// Whether to show registers for the Amiga's chip rather than the
    /// Ultrasound's.
    let isPaula: Bool
    private let mixer: [StateColumn<VoiceState>]
    /// By 1-based number. See `PaulaRegisters.sampleAddresses(in:)`.
    private let sampleAddresses: [Int: Int]
    private let ultrasoundRate: Double

    init(info: ModuleInfo, sampleAddresses: [Int: Int]) {
        let type = info.originalType.isEmpty ? info.type : info.originalType
        let hasInstruments = !info.instrumentNames.isEmpty
        isPaula = PaulaRegisters.canPlay(type: type, channelCount: info.numChannels)
        mixer = StateColumns.mixer(hasInstruments: hasInstruments)
        self.sampleAddresses = sampleAddresses
        // Notes of instruments can ring on in extra voices, so assume the
        // tracker asked for all of them.
        ultrasoundRate = UltrasoundRegisters.outputRate(
            voiceCount: hasInstruments ? UltrasoundRegisters.voiceCount : info.numChannels
        )
    }

    var mixerTitles: String { mixer.titleLine() }
    var registerTitles: String { isPaula ? StateColumns.paula.titleLine() : StateColumns.ultrasound.titleLine() }
    var oplTitles: String { StateColumns.opl.titleLine() }

    /// The channel's number, with a plus if the voice is an earlier note
    /// still ringing.
    func channelName(_ voice: VoiceState) -> String {
        let number = voice.channel.map { String($0 + 1) } ?? "?"
        let name = number + (voice.flags.contains(.background) ? "+" : "")
        return name.padding(toLength: 3, withPad: " ", startingAt: 0)
    }

    func mixerLine(_ voice: VoiceState) -> String {
        mixer.line(for: voice.isActive ? voice : nil)
    }

    /// `index` is the voice's place in `PlaybackState.voices`. The Ultrasound
    /// has registers for only the first 32.
    func registerLine(_ voice: VoiceState, index: Int) -> String {
        if isPaula {
            let address = voice.sample.flatMap { sampleAddresses[$0] }
            return StateColumns.paula.line(for: address.flatMap { PaulaRegisters(voice: voice, sampleAddress: $0) })
        }
        let registers = index < UltrasoundRegisters.voiceCount
            ? UltrasoundRegisters(voice: voice, outputRate: ultrasoundRate) : nil
        return StateColumns.ultrasound.line(for: registers)
    }

    func oplLine(_ voice: VoiceState) -> String {
        StateColumns.opl.line(for: voice.opl)
    }

    var footnote: String {
        let derived = isPaula
            ? String(localized: """
                Samples are mixed in software, so the Paula registers are what an Amiga player would have written, \
                in hex. Addresses count from the first sample; lengths are in words.
                """)
            : String(localized: """
                Samples are mixed in software, so the Ultrasound registers are what a DOS player would have \
                written for a Gravis Ultrasound, in hex. Addresses count from the start of each sample.
                """)
        return derived + " " + StateColumns.flagLegend
    }
}
