import Accelerate
import Foundation
import OpenMPTKit

/// A small picture of what a sample sounds like over its whole length: time
/// from left to right, low to high frequency from bottom to top.
nonisolated struct Spectrogram: Sendable, Equatable {
    static let columns = 256
    static let rows = 40
    /// Anything this far below the loudest point is dark.
    private static let rangeInDecibels: Float = 55

    /// Loudness, 0...255: `rows` rows of `columns`, highest frequency first.
    let values: [UInt8]

    /// `nil` if the sample is too short for a spectrogram to say much.
    init?(_ sample: SampleData) {
        let size = Self.windowSize(rate: sample.middleCRate)
        guard sample.length >= 4 * size,
              let transform = try? vDSP.DiscreteFourierTransform(
                  previous: nil, count: size, direction: .forward, transformType: .complexComplex, ofType: Float.self
              ) else {
            return nil
        }
        let binCount = size / 2
        let window = (0..<size).map { 0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(size)) }
        let silence = [Float](repeating: 0, count: size)

        var magnitudes: [Float] = []
        magnitudes.reserveCapacity(Self.columns * binCount)
        for column in 0..<Self.columns {
            let center = (Double(column) + 0.5) / Double(Self.columns) * Double(sample.length)
            let start = min(max(Int(center) - size / 2, 0), sample.length - size)
            var input = silence
            for channel in sample.channels {
                for i in 0..<size {
                    input[i] += channel[start + i] * window[i]
                }
            }
            let output = transform.transform(real: input, imaginary: silence)
            for bin in 0..<binCount {
                magnitudes.append(hypot(output.real[bin], output.imaginary[bin]))
            }
        }

        let peak = magnitudes.max() ?? 0
        guard peak > 0 else {
            values = [UInt8](repeating: 0, count: Self.rows * Self.columns)
            return
        }
        let levels = magnitudes.map { magnitude in
            max(0, 1 + 20 * log10(max(magnitude / peak, 1e-6)) / Self.rangeInDecibels)
        }

        var values: [UInt8] = []
        values.reserveCapacity(Self.rows * Self.columns)
        for row in 0..<Self.rows {
            // Squared, to give low frequencies more of the height.
            let height = 1 - Float(row) / Float(Self.rows - 1)
            let position = height * height * Float(binCount - 1)
            let bin = min(Int(position), binCount - 2)
            let fraction = position - Float(bin)
            for column in 0..<Self.columns {
                let index = column * binCount + bin
                let level = levels[index] * (1 - fraction) + levels[index + 1] * fraction
                // Dims the quiet parts so the shape of the sound stands out.
                values.append(UInt8(pow(level, 1.3) * 255))
            }
        }
        self.values = values
    }

    /// About 30 ms at the sample's middle C rate: short enough to separate
    /// drum hits, long enough to separate notes.
    private static func windowSize(rate: Double) -> Int {
        if rate < 16_000 {
            256
        } else if rate < 32_000 {
            512
        } else {
            1024
        }
    }
}
