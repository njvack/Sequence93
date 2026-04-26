import AVFoundation
import SwiftModEngine

final class AudioEngine: @unchecked Sendable {
    static let sampleRate: Double = 44100

    // Read on the audio render thread — plain var, no @Observable, to avoid lock overhead.
    var isPlaying = false

    private var renderer: ModuleRenderer?
    private let avEngine: AVAudioEngine
    private var sourceNode: AVAudioSourceNode?

    init() {
        avEngine = AVAudioEngine()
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
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: format)
        sourceNode = node
        do {
            try avEngine.start()
        } catch {
            print("AudioEngine: failed to start: \(error)")
        }
    }

    func setRenderer(_ newRenderer: ModuleRenderer?) {
        isPlaying = false
        renderer = newRenderer
    }
}
