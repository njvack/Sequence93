import Foundation
import OpenMPTKit

/// The text of the player state window's table, for one song.
nonisolated struct VoiceTable {
    /// Each channel has two rows that are always there, so nothing moves when
    /// a voice comes or goes.
    struct Row: Identifiable {
        let id: Int
        /// 0-based.
        let channel: Int
        let name: String
        /// `nil` if nothing is sounding.
        let voice: VoiceState?
        /// The voice's place in `PlaybackState.voices`.
        let voiceIndex: Int
    }

    /// Whether to show registers for the Amiga's chip rather than the
    /// Ultrasound's.
    let isPaula: Bool
    private let mixer: [StateColumn<VoiceState>]
    /// By 1-based number. See `PaulaRegisters.sampleAddresses(in:)`.
    private let sampleAddresses: [Int: Int]
    private let ultrasoundRate: Double
    private let channelCount: Int

    init(info: ModuleInfo, sampleAddresses: [Int: Int]) {
        let type = info.originalType.isEmpty ? info.type : info.originalType
        let hasInstruments = !info.instrumentNames.isEmpty
        isPaula = PaulaRegisters.canPlay(type: type, channelCount: info.numChannels)
        mixer = StateColumns.mixer(hasInstruments: hasInstruments)
        self.sampleAddresses = sampleAddresses
        channelCount = info.numChannels
        // Notes of instruments can ring on in extra voices, so assume the
        // tracker asked for all of them.
        ultrasoundRate = UltrasoundRegisters.outputRate(
            voiceCount: hasInstruments ? UltrasoundRegisters.voiceCount : info.numChannels
        )
    }

    var mixerTitles: String { mixer.titleLine() }
    var registerTitles: String { isPaula ? StateColumns.paula.titleLine() : StateColumns.ultrasound.titleLine() }
    var oplTitles: String { StateColumns.opl.titleLine() }

    var channelTitle: String { Self.paddedName("CH") }

    /// For each channel, the note it's playing, then an earlier note of its
    /// own that is still sounding. If there are several, that's the loudest,
    /// and the name says how many.
    func rows(for voices: [VoiceState]) -> [Row] {
        var current: [Int: Int] = [:]
        var earlier: [Int: [Int]] = [:]
        for (index, voice) in voices.enumerated() where voice.isActive {
            guard let channel = voice.channel else {
                continue
            }
            if voice.flags.contains(.background) {
                earlier[channel, default: []].append(index)
            } else {
                current[channel] = index
            }
        }
        return (0..<channelCount).flatMap { channel in
            let ringing = earlier[channel] ?? []
            let loudest = ringing.max { voices[$0].finalVolume < voices[$1].finalVolume }
            let count = ringing.count > 1 ? " ×\(ringing.count)" : ""
            return [
                row(channel * 2, channel, "\(channel + 1)", voices, current[channel]),
                row(channel * 2 + 1, channel, "\(channel + 1)+\(count)", voices, loudest),
            ]
        }
    }

    func mixerLine(_ row: Row) -> String {
        mixer.line(for: row.voice)
    }

    /// The Ultrasound has registers for only the first 32 voices.
    func registerLine(_ row: Row) -> String {
        if isPaula {
            let registers = row.voice.flatMap { voice in
                voice.sample.flatMap { sampleAddresses[$0] }.flatMap { PaulaRegisters(voice: voice, sampleAddress: $0) }
            }
            return StateColumns.paula.line(for: registers)
        }
        let registers = row.voiceIndex < UltrasoundRegisters.voiceCount
            ? row.voice.flatMap { UltrasoundRegisters(voice: $0, outputRate: ultrasoundRate) } : nil
        return StateColumns.ultrasound.line(for: registers)
    }

    func oplLine(_ row: Row) -> String {
        StateColumns.opl.line(for: row.voice?.opl)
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
        let plus = String(localized: """
            A + row is an earlier note of that channel, still sounding after a new one started. \
            ×3 means there are three, and the loudest is shown.
            """)
        return [plus, derived, StateColumns.flagLegend].joined(separator: " ")
    }
}

// MARK: - Private

private nonisolated extension VoiceTable {
    func row(_ id: Int, _ channel: Int, _ name: String, _ voices: [VoiceState], _ index: Int?) -> Row {
        Row(id: id, channel: channel, name: Self.paddedName(name), voice: index.map { voices[$0] }, voiceIndex: index ?? 0)
    }

    /// Wide enough for "64+ ×12".
    static func paddedName(_ name: String) -> String {
        name.padding(toLength: 7, withPad: " ", startingAt: 0)
    }
}
