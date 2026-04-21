import AppKit
import AVFoundation
import Observation
import SwiftModCore
import SwiftModFormats
import SwiftModEngine

@Observable
final class AudioPlayer: @unchecked Sendable {
    var currentModule: Module?
    var isPlaying = false

    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0

    // @ObservationIgnored on audio-pipeline properties: @Observable wraps reads with
    // observation registrar calls (locks), which must never happen on the real-time render thread.
    @ObservationIgnored private var renderer: ModuleRenderer?
    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private var sourceNode: AVAudioSourceNode?

    private static let sampleRate: Double = 44100

    init() {
        engine = AVAudioEngine()

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Self.sampleRate,
            channels: 2,
            interleaved: false
        )!
        let node = AVAudioSourceNode(format: format) { [self] _, _, frameCount, audioBufferList in
            let count = Int(frameCount)
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let leftRaw = abl[0].mData, let rightRaw = abl[1].mData else { return noErr }
            let left = UnsafeMutableBufferPointer(start: leftRaw.assumingMemoryBound(to: Float.self), count: count)
            let right = UnsafeMutableBufferPointer(start: rightRaw.assumingMemoryBound(to: Float.self), count: count)
            if self.isPlaying {
                self.renderer?.render(left: left, right: right, frameCount: count)
            } else {
                left.update(repeating: 0)
                right.update(repeating: 0)
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node

        do {
            try engine.start()
        } catch {
            print("AudioPlayer: engine failed to start: \(error)")
        }
    }

    func load(_ url: URL) throws {
        // isPlaying = false before swapping renderer so the audio thread renders silence
        // during the handoff — no engine pause needed.
        isPlaying = false
        let data = try Data(contentsOf: url)
        let module = try MODLoader.load(data)
        currentModule = module
        let newRenderer = ModuleRenderer(module: module, sampleRate: Int(Self.sampleRate))
        newRenderer.onRow = { [weak self] order, row in
            DispatchQueue.main.async {
                guard let self else { return }
                self.orderIndex = order
                self.rowIndex = row
                self.patternIndex = self.renderer?.module.patternOrder[order] ?? 0
            }
        }
        renderer = newRenderer
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }

    func play() {
        guard currentModule != nil else { return }
        isPlaying = true
    }

    func pause() {
        isPlaying = false
    }

    func stop() {
        isPlaying = false
        renderer?.seek(toOrder: 0, row: 0)
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }
}
