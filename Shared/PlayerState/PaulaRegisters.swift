import OpenMPTKit

/// What a voice would look like in the registers of Paula, the Amiga's sound
/// chip.
///
/// libopenmpt mixes in software and has no Paula, so these are worked out from
/// its voice state: the values an Amiga replay routine would have written.
nonisolated struct PaulaRegisters: Equatable {
    /// Cycles per second in a PAL Amiga. The period register divides this.
    static let clock = 3_546_895.0
    static let channelCount = 4

    /// libopenmpt's names for formats that came from the Amiga.
    private static let amigaTypes: Set<String> = [
        "mod", "nst", "m15", "stk", "st26", "stp", "ice", "pt36", "fst", "unic", "okt", "med", "digi",
        "sfx", "sfx2", "fc", "fc13", "fc14", "smod", "puma", "gmc", "ims", "etx",
    ]

    /// AUDxLC and AUDxLEN when the note starts. The length is in 2-byte words.
    let location: Int
    let length: Int
    /// AUDxPER: clock cycles per sample. Higher is lower.
    let period: Int
    /// AUDxVOL, 0...64.
    let volume: Int
    /// AUDxLC and AUDxLEN as rewritten once the note is going, for Paula to
    /// pick up at the end of the sample. Without a loop, that's one silent word.
    let loopLocation: Int
    let loopLength: Int

    /// Whether the song could have played on Paula directly. With more than
    /// four channels, Amiga players mixed in software too.
    static func canPlay(type: String, channelCount: Int) -> Bool {
        amigaTypes.contains(type) && channelCount <= Self.channelCount
    }

    /// `sampleAddress` is where the voice's sample starts in memory. `nil` if
    /// nothing is playing.
    init?(voice: VoiceState, sampleAddress: Int) {
        guard voice.isActive, !voice.flags.contains(.opl), voice.frequency > 0 else {
            return nil
        }
        location = sampleAddress
        length = voice.sampleLength / 2
        period = Int((Self.clock / voice.frequency).rounded())
        volume = Int((Double(voice.finalVolume) / 256).rounded())
        if voice.flags.contains(.loop) {
            loopLocation = sampleAddress + voice.loopStart
            loopLength = (voice.loopEnd - voice.loopStart) / 2
        } else {
            loopLocation = sampleAddress
            loopLength = 1
        }
    }

    /// Where each sample starts, by 1-based number, with samples laid end to
    /// end from address 0, the way a MOD file has them. Off the main actor
    /// because it reads every sample.
    @concurrent
    static func sampleAddresses(in info: ModuleInfo) async -> [Int: Int] {
        var addresses: [Int: Int] = [:]
        var next = 0
        for number in info.sampleNames.indices.map({ $0 + 1 }) {
            addresses[number] = next
            next += info.sampleData(number)?.length ?? 0
        }
        return addresses
    }
}
