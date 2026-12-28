import Foundation
import OpenMPTKit
import Testing
@testable import Sequence93

@MainActor
struct PlayerStateTests {
    /// The first voice of a song that plays an 8,000-byte looped sample at
    /// C-2, period 428.
    private func voice() throws -> VoiceState {
        let renderer = Renderer(module: try Module(data: songData))
        var left = [Float](repeating: 0, count: 480)
        var right = left
        _ = renderer.render(left: &left, right: &right, frameCount: 480)
        return try #require(renderer.state.voices.first)
    }

    private var songData: Data {
        Fixtures.mod(title: "Voice", loopedSample: (0..<8000).map { UInt8($0 % 2 == 0 ? 64 : 192) })
    }

    // MARK: - Paula

    @Test func paulaRegistersAreWhatAnAmigaWouldHave() throws {
        let registers = try #require(PaulaRegisters(voice: try voice(), sampleAddress: 0x1000))
        #expect(registers.location == 0x1000)
        #expect(registers.length == 4000)
        #expect(registers.period == 428)
        #expect(registers.volume == 64)
        #expect(registers.loopLocation == 0x1000)
        #expect(registers.loopLength == 4000)
    }

    @Test func withoutALoopPaulaRepeatsOneWord() throws {
        var voice = try voice()
        voice.flags.remove(.loop)
        let registers = try #require(PaulaRegisters(voice: voice, sampleAddress: 0x1000))
        #expect(registers.loopLocation == 0x1000)
        #expect(registers.loopLength == 1)
    }

    @Test func silentVoicesHaveNoRegisters() throws {
        var voice = try voice()
        voice.flags.remove(.active)
        #expect(PaulaRegisters(voice: voice, sampleAddress: 0) == nil)
        #expect(UltrasoundRegisters(voice: voice, outputRate: 44_100) == nil)
    }

    @Test func onlyFourChannelAmigaFormatsPlayOnPaula() {
        #expect(PaulaRegisters.canPlay(type: "mod", channelCount: 4))
        #expect(!PaulaRegisters.canPlay(type: "mod", channelCount: 8))
        #expect(!PaulaRegisters.canPlay(type: "s3m", channelCount: 4))
    }

    @Test func samplesAreLaidEndToEnd() async throws {
        let info = try ModuleInfo(data: songData)
        let addresses = await PaulaRegisters.sampleAddresses(in: info)
        #expect(addresses[1] == 0)
        #expect(addresses[2] == 8000)
        #expect(addresses.count == 31)
    }

    // MARK: - Ultrasound

    @Test func ultrasoundRegistersDescribeTheVoice() throws {
        var voice = try voice()
        voice.frequency = 22_050
        voice.position = 1234.5
        voice.loopStart = 1000
        voice.loopEnd = 3000
        voice.finalVolume = 16384
        voice.finalPanning = 256
        voice.flags.insert([.pingPongLoop, .backwards])
        let registers = try #require(UltrasoundRegisters(voice: voice, outputRate: 44_100))
        #expect(registers.control == 0x58)
        #expect(registers.frequency == 512)
        #expect(registers.start == 1000 && registers.end == 3000)
        #expect(registers.current == 1234)
        #expect(registers.volume == 0xFFF0)
        #expect(registers.pan == 15)
    }

    @Test func ultrasoundVolumeIsLogarithmic() {
        #expect(UltrasoundRegisters.volumeRegister(0) == 0)
        // Half as loud is one less in the exponent.
        #expect(UltrasoundRegisters.volumeRegister(0.5) == 0xEFF0)
        #expect(UltrasoundRegisters.volumeRegister(2) == 0xFFF0)
    }

    @Test func ultrasoundSlowsDownWithMoreVoices() {
        #expect(UltrasoundRegisters.outputRate(voiceCount: 4) == 44_100)
        #expect(UltrasoundRegisters.outputRate(voiceCount: 28) == 22_050)
        #expect(UltrasoundRegisters.outputRate(voiceCount: 64) == UltrasoundRegisters.outputRate(voiceCount: 32))
    }

    // MARK: - Table

    @Test func rowsLineUpWithTheirTitles() async throws {
        let info = try ModuleInfo(data: songData)
        let table = VoiceTable(info: info, sampleAddresses: await PaulaRegisters.sampleAddresses(in: info))
        var voice = try voice()
        #expect(table.isPaula)
        #expect(table.mixerLine(voice).count == table.mixerTitles.count)
        #expect(table.registerLine(voice, index: 0) == "00000 0FA0 01AC  40   00000 0FA0")
        #expect(table.oplLine(voice).count == table.oplTitles.count)
        #expect(table.channelName(voice) == "1  ")

        voice.flags.remove(.active)
        #expect(table.mixerLine(voice).count == table.mixerTitles.count)
        #expect(table.registerLine(voice, index: 0).count == table.registerTitles.count)
        voice.flags.insert(.background)
        #expect(table.channelName(voice) == "1+ ")
    }
}
