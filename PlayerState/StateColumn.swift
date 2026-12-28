import Foundation
import OpenMPTKit

/// A column of one of the player state window's fixed-width tables.
///
/// Each table row is a single line of text, because the numbers change on
/// every frame and a line is much cheaper to draw than a view per number.
nonisolated struct StateColumn<Value>: Sendable {
    let title: String
    /// In characters.
    let width: Int
    let text: @Sendable (Value) -> String

    init(_ title: String, width: Int, text: @escaping @Sendable (Value) -> String) {
        self.title = title
        self.width = width
        self.text = text
    }
}

nonisolated extension Array {
    func titleLine<Value>() -> String where Element == StateColumn<Value> {
        map { padded($0.title, to: $0.width) }.joined(separator: " ")
    }

    /// `nil` makes a row of dots.
    func line<Value>(for value: Value?) -> String where Element == StateColumn<Value> {
        map { padded(value.map($0.text) ?? "·", to: $0.width) }.joined(separator: " ")
    }
}

private nonisolated func padded(_ text: String, to width: Int) -> String {
    String(repeating: " ", count: Swift.max(0, width - text.count)) + text
}

private nonisolated func hex(_ value: some BinaryInteger, _ digits: Int) -> String {
    let text = String(value, radix: 16, uppercase: true)
    return String(repeating: "0", count: max(0, digits - text.count)) + text
}

// MARK: - Columns

nonisolated enum StateColumns {
    /// libopenmpt's own state. `hasInstruments` adds what only instruments have.
    static func mixer(hasInstruments: Bool) -> [StateColumn<VoiceState>] {
        var columns: [StateColumn<VoiceState>] = []
        if hasInstruments {
            columns.append(StateColumn("INS", width: 3) { $0.instrument.map { hex($0, 2) } ?? "·" })
        }
        columns += [
            StateColumn("SMP", width: 3) { $0.sample.map { hex($0, 2) } ?? "·" },
            StateColumn("NOTE", width: 4) { $0.note.map(noteName) ?? "·" },
            StateColumn("HZ", width: 6) { $0.frequency > 0 ? String(Int($0.frequency.rounded())) : "·" },
            StateColumn("POS", width: 7) { String(max(0, Int($0.position))) },
            StateColumn("LENGTH", width: 7) { String($0.sampleLength) },
            StateColumn("LOOP", width: 15) { voice in
                let loops = voice.flags.contains(.loop) || voice.flags.contains(.sustainLoop)
                return loops ? "\(voice.loopStart)-\(voice.loopEnd)" : "·"
            },
            StateColumn("VOL", width: 3) { String($0.volume / 4) },
            StateColumn("OUT", width: 3) { String($0.finalVolume / 256) },
            StateColumn("PAN", width: 4) { panName($0.finalPanning) },
        ]
        if hasInstruments {
            columns += [
                StateColumn("FADE", width: 4) { "\($0.fadeout * 100 / 65536)%" },
                StateColumn("VENV", width: 4) { String($0.volumeEnvelopePosition) },
                StateColumn("PENV", width: 4) { String($0.panningEnvelopePosition) },
                StateColumn("FENV", width: 4) { String($0.pitchEnvelopePosition) },
            ]
        }
        columns.append(StateColumn("FLAGS", width: flagLetters.count, text: flagText))
        return columns
    }

    static let paula: [StateColumn<PaulaRegisters>] = [
        StateColumn("LC", width: 5) { hex($0.location, 5) },
        StateColumn("LEN", width: 4) { hex($0.length, 4) },
        StateColumn("PER", width: 4) { hex($0.period, 4) },
        StateColumn("VOL", width: 3) { hex($0.volume, 2) },
        StateColumn("LOOP LC", width: 7) { hex($0.loopLocation, 5) },
        StateColumn("LEN", width: 4) { hex($0.loopLength, 4) },
    ]

    static let ultrasound: [StateColumn<UltrasoundRegisters>] = [
        StateColumn("CTRL", width: 4) { hex($0.control, 2) },
        StateColumn("FREQ", width: 4) { hex($0.frequency, 4) },
        StateColumn("START", width: 5) { hex($0.start, 5) },
        StateColumn("END", width: 5) { hex($0.end, 5) },
        StateColumn("CURR", width: 5) { hex($0.current, 5) },
        StateColumn("VOL", width: 4) { hex($0.volume, 4) },
        StateColumn("PAN", width: 3) { hex($0.pan, 1) },
    ]

    /// Titles are the registers' numbers. Those with two values are the
    /// modulator's and the carrier's.
    static let opl: [StateColumn<OPLRegisters>] = [
        StateColumn("VOICE", width: 5) { String($0.voice + 1) },
        StateColumn("20", width: 5) { "\(hex($0.modulator.characteristics, 2)) \(hex($0.carrier.characteristics, 2))" },
        StateColumn("40", width: 5) { "\(hex($0.modulator.level, 2)) \(hex($0.carrier.level, 2))" },
        StateColumn("60", width: 5) { "\(hex($0.modulator.attackDecay, 2)) \(hex($0.carrier.attackDecay, 2))" },
        StateColumn("80", width: 5) { "\(hex($0.modulator.sustainRelease, 2)) \(hex($0.carrier.sustainRelease, 2))" },
        StateColumn("E0", width: 5) { "\(hex($0.modulator.waveform, 2)) \(hex($0.carrier.waveform, 2))" },
        StateColumn("A0", width: 2) { hex($0.frequencyLow, 2) },
        StateColumn("B0", width: 2) { hex($0.keyOnBlock, 2) },
        StateColumn("C0", width: 2) { hex($0.feedbackConnection, 2) },
    ]

    private static let flagLetters: [(letter: String, flag: VoiceState.Flags)] = [
        ("L", .loop), ("P", .pingPongLoop), ("S", .sustainLoop), ("B", .backwards), ("K", .keyOff),
        ("F", .noteFade), ("R", .filter), ("A", .amigaFilter), ("U", .surround), ("M", .muted),
    ]

    static let flagLegend = String(localized: """
        Flags: L loop, P ping-pong, S sustain loop, B backwards, K key off, F fading, R resonant filter, \
        A Amiga filter, U surround, M muted.
        """)

    private static func flagText(_ voice: VoiceState) -> String {
        flagLetters.map { voice.flags.contains($0.flag) ? $0.letter : "·" }.joined()
    }

    /// Notes count from 1, and 61 is C-5, as in the pattern view.
    private static func noteName(_ note: Int) -> String {
        let names = ["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"]
        return "\(names[(note - 1) % 12])\((note - 1) / 12)"
    }

    /// `panning` is 0...256.
    private static func panName(_ panning: Int) -> String {
        let percent = (panning - 128) * 100 / 128
        return percent == 0 ? "C" : "\(percent < 0 ? "L" : "R")\(abs(percent))"
    }
}
