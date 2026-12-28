import OpenMPTKit

/// What the inspector draws for one sample.
nonisolated struct SamplePicture: Sendable, Equatable {
    enum Content: Sendable, Equatable {
        case spectrogram(Spectrogram)
        /// Every frame, -1...1. For samples too short for a spectrogram,
        /// which are often a single cycle of a wave.
        case waveform([Float])
    }

    let content: Content
    /// The part that repeats, as fractions of the sample's length.
    let loop: Range<Double>?

    init(_ sample: SampleData) {
        if let spectrogram = Spectrogram(sample) {
            content = .spectrogram(spectrogram)
        } else {
            let scale = 1 / Float(max(sample.channels.count, 1))
            content = .waveform((0..<sample.length).map { frame in
                sample.channels.reduce(0) { $0 + $1[frame] } * scale
            })
        }
        let length = Double(max(sample.length, 1))
        loop = (sample.loop ?? sample.sustainLoop).map {
            Double($0.frames.lowerBound) / length..<Double($0.frames.upperBound) / length
        }
    }

    /// Pictures of a module's samples, by 1-based number. Samples without a
    /// waveform have none. Off the main actor because it reads every sample.
    @concurrent
    static func all(in info: ModuleInfo) async -> [Int: SamplePicture] {
        var pictures: [Int: SamplePicture] = [:]
        for index in info.sampleNames.indices {
            guard !Task.isCancelled else {
                break
            }
            if let sample = info.sampleData(index + 1), sample.length > 0 {
                pictures[index + 1] = SamplePicture(sample)
            }
        }
        return pictures
    }
}
