import Foundation
import Observation
import OpenMPTKit

@Observable
final class PlayerSession {
    var currentModule: Module?
    var isPlaying = false

    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0
    private(set) var lastInstrumentPerChannel: [Int?] = []

    @ObservationIgnored private let audioEngine = AudioEngine()

    func load(_ url: URL) throws {
        let module = try Module(url: url)
        module.setRepeatCount(0)
        isPlaying = false
        audioEngine.setModule(module)
        currentModule = module
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
        lastInstrumentPerChannel = Array(repeating: nil, count: module.numChannels)
    }

    func play() {
        guard currentModule != nil else { return }
        audioEngine.isPlaying = true
        isPlaying = true
    }

    func pause() {
        audioEngine.isPlaying = false
        isPlaying = false
    }

    func stop() {
        audioEngine.isPlaying = false
        isPlaying = false
        currentModule?.seek(toSeconds: 0)
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }

    /// Call from CADisplayLink each frame to sync observable state with libopenmpt.
    func updatePlaybackState() {
        guard let module = currentModule else { return }
        orderIndex = module.currentOrder
        rowIndex = module.currentRow
        patternIndex = module.currentPattern
        for ch in 0..<lastInstrumentPerChannel.count {
            let raw = module.cellFormatted(
                pattern: patternIndex, row: rowIndex, channel: ch, field: .instrument
            ).trimmingCharacters(in: .whitespaces)
            if !raw.isEmpty, raw != "00", let idx = Int(raw, radix: 16), idx > 0 {
                lastInstrumentPerChannel[ch] = idx
            }
        }
    }
}
