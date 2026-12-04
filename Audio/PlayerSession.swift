import Foundation
import Observation
import OpenMPTKit

@Observable
final class PlayerSession {
    /// The UI's copy of the loaded module, for pattern data, names, and metadata.
    /// Main thread only. The audio engine renders from its own separate instance,
    /// because libopenmpt modules can't be shared across threads.
    var currentModule: Module?
    var isPlaying = false

    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0
    private(set) var lastInstrumentPerChannel: [Int?] = []

    @ObservationIgnored private let audioEngine = AudioEngine()

    func load(_ url: URL) throws {
        let displayModule = try Module(url: url)
        let playbackModule = try Module(url: url)
        playbackModule.setRepeatCount(0)
        isPlaying = false
        audioEngine.setModule(playbackModule)
        currentModule = displayModule
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
        lastInstrumentPerChannel = Array(repeating: nil, count: displayModule.numChannels)
    }

    func play() {
        guard currentModule != nil else { return }
        audioEngine.play()
        isPlaying = true
    }

    func pause() {
        audioEngine.pause()
        isPlaying = false
    }

    func stop() {
        audioEngine.stop()
        isPlaying = false
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }

    /// Call from CADisplayLink each frame to sync observable state with the audio engine.
    func updatePlaybackState() {
        guard let module = currentModule else { return }
        let position = audioEngine.position
        orderIndex = position.order
        rowIndex = position.row
        patternIndex = position.pattern
        if position.ended, isPlaying {
            isPlaying = false
        }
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
