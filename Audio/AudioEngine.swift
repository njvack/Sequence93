import AVFoundation
import OpenMPTKit

final class AudioEngine: @unchecked Sendable {
    static let sampleRate: Double = 44100

    // Read on the audio render thread — plain var, no @Observable, to avoid lock overhead.
    var isPlaying = false

    private var module: Module?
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
            guard let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            if self.isPlaying, let module = self.module {
                module.renderStereo(
                    sampleRate: Int32(Self.sampleRate),
                    frameCount: count,
                    left: leftPtr,
                    right: rightPtr
                )
            } else {
                leftPtr.initialize(repeating: 0, count: count)
                rightPtr.initialize(repeating: 0, count: count)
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

    func setModule(_ newModule: Module?) {
        isPlaying = false
        module = newModule
    }
}
