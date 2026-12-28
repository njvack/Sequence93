import OpenMPTKit

nonisolated extension SampleData {
    /// The waveform with a stereo sample's sides mixed together.
    var mono: [Float] {
        guard channels.count > 1 else {
            return channels.first ?? []
        }
        let scale = 1 / Float(channels.count)
        return (0..<length).map { frame in
            channels.reduce(0) { $0 + $1[frame] } * scale
        }
    }

    /// A module's waveforms by 1-based sample number. Off the main actor
    /// because it reads every sample.
    @concurrent
    static func monoWaveforms(in info: ModuleInfo) async -> [Int: [Float]] {
        var waveforms: [Int: [Float]] = [:]
        for index in info.sampleNames.indices {
            guard !Task.isCancelled else {
                break
            }
            if let sample = info.sampleData(index + 1), sample.length > 0 {
                waveforms[index + 1] = sample.mono
            }
        }
        return waveforms
    }
}
