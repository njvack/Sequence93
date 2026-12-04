import AVFoundation
import OpenMPTKit
import Synchronization

/// Owns the real-time render path.
///
/// libopenmpt modules are not thread-safe, so the `Module` passed to `setModule(_:)`
/// must be used *only* through this engine. The UI keeps its own separate `Module`
/// instance of the same file for pattern data and metadata.
///
/// Threading:
/// - Control (module swap, play/pause, seek) goes through `control`. The render thread
///   only ever *tries* the lock; if the main thread holds it, that buffer renders
///   silence rather than blocking the audio thread.
/// - Playback position flows back through `packedPosition`, a single lock-free atomic,
///   so the UI can poll it every frame without touching the lock.
///
/// `nonisolated` because the target defaults to MainActor isolation, and the render
/// block must not inherit it — it runs on the real-time audio thread.
/// `@unchecked Sendable` because `AVAudioEngine` isn't `Sendable`; it's only touched
/// during init.
nonisolated final class AudioEngine: @unchecked Sendable {
    static let sampleRate: Double = 44100

    struct Position: Equatable {
        var order = 0
        var pattern = 0
        var row = 0
        /// True once the song has played to its end. Cleared by `play()`, `stop()`,
        /// and `setModule(_:)`.
        var ended = false
    }

    private struct ControlState {
        var module: Module?
        var isPlaying = false
        var ended = false
    }

    private let control = Mutex(ControlState())
    private let packedPosition = Atomic<UInt64>(0)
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

            // Never block here: if the main thread holds the lock, output silence.
            let rendered = self.control.withLockIfAvailable { state -> Int in
                guard state.isPlaying, let module = state.module else { return 0 }
                let rendered = module.renderStereo(
                    sampleRate: Int32(Self.sampleRate),
                    frameCount: count,
                    left: leftPtr,
                    right: rightPtr
                )
                if rendered < count {
                    state.isPlaying = false
                    state.ended = true
                }
                self.publishPosition(of: module, ended: state.ended)
                return rendered
            } ?? 0

            // libopenmpt leaves the tail untouched at end of song; zero it.
            if rendered < count {
                (leftPtr + rendered).initialize(repeating: 0, count: count - rendered)
                (rightPtr + rendered).initialize(repeating: 0, count: count - rendered)
            }
            return noErr
        }
        avEngine.attach(node)
        sourceNode = node
        do {
            try avEngine.connectNode(node, to: avEngine.mainMixerNode, format: format)
            try avEngine.start()
        } catch {
            print("AudioEngine: failed to start: \(error)")
        }
    }

    /// Latest position published by the render thread. Lock-free; safe to call every frame.
    var position: Position {
        let packed = packedPosition.load(ordering: .acquiring)
        return Position(
            order: Int(packed & 0xFFFF),
            pattern: Int((packed >> 16) & 0xFFFF),
            row: Int((packed >> 32) & 0xFFFF),
            ended: (packed >> 48) & 1 == 1
        )
    }

    /// Hands a module to the render thread. The caller must not use `newModule` afterwards.
    func setModule(_ newModule: Module?) {
        control.withLock { state in
            state.module = newModule
            state.isPlaying = false
            state.ended = false
        }
        packedPosition.store(0, ordering: .releasing)
    }

    func play() {
        control.withLock { state in
            if state.ended, let module = state.module {
                module.seek(toSeconds: 0)
                state.ended = false
                publishPosition(of: module, ended: false)
            }
            state.isPlaying = state.module != nil
        }
    }

    func pause() {
        control.withLock { $0.isPlaying = false }
    }

    func stop() {
        control.withLock { state in
            state.isPlaying = false
            state.ended = false
            if let module = state.module {
                module.seek(toSeconds: 0)
                publishPosition(of: module, ended: false)
            }
        }
    }

    /// Must be called while holding `control`, since it reads from the module.
    private func publishPosition(of module: Module, ended: Bool) {
        let order = UInt64(UInt16(clamping: module.currentOrder))
        let pattern = UInt64(UInt16(clamping: module.currentPattern))
        let row = UInt64(UInt16(clamping: module.currentRow))
        let packed = order | (pattern << 16) | (row << 32) | ((ended ? 1 : 0) << 48)
        packedPosition.store(packed, ordering: .releasing)
    }
}
