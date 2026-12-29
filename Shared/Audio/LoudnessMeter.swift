import Foundation

/// Measures the loudness of 48 kHz stereo audio the way ITU-R BS.1770 does:
/// filtered to match how loud we hear each frequency, and ignoring the quiet
/// parts, so a long intro doesn't make a song seem quieter than it is.
nonisolated struct LoudnessMeter {
    static let sampleRate = 48_000
    /// Blocks quieter than this are silence. In LUFS, as all loudness here is.
    static let silence = -70.0

    /// Energy is summed over steps of 100 ms. A block is four steps long, and
    /// a new block starts at every step.
    private static let framesPerStep = sampleRate / 10
    private static let stepsPerBlock = 4
    /// Blocks this much quieter than the average don't count.
    private static let relativeGate = -10.0

    /// The highest sample so far, where 1 is full scale.
    private(set) var peak: Float = 0
    private var leftFilter = KWeighting()
    private var rightFilter = KWeighting()
    private var stepEnergies: [Double] = []
    private var energy = 0.0
    private var framesInStep = 0

    mutating func add(left: Float, right: Float) {
        peak = max(peak, abs(left), abs(right))
        let l = leftFilter.process(Double(left))
        let r = rightFilter.process(Double(right))
        energy += l * l + r * r
        framesInStep += 1
        if framesInStep == Self.framesPerStep {
            stepEnergies.append(energy / Double(Self.framesPerStep))
            energy = 0
            framesInStep = 0
        }
    }

    /// Loudness of everything added so far, or nil if it's silent or shorter
    /// than one block.
    var loudness: Double? {
        guard stepEnergies.count >= Self.stepsPerBlock else {
            return nil
        }
        let blocks = (0...(stepEnergies.count - Self.stepsPerBlock)).map { start in
            stepEnergies[start..<(start + Self.stepsPerBlock)].reduce(0, +) / Double(Self.stepsPerBlock)
        }
        let audible = blocks.filter { Self.loudness(ofEnergy: $0) > Self.silence }
        guard !audible.isEmpty else {
            return nil
        }
        let gate = Self.loudness(ofEnergy: Self.mean(audible)) + Self.relativeGate
        return Self.loudness(ofEnergy: Self.mean(audible.filter { Self.loudness(ofEnergy: $0) > gate }))
    }

    private static func loudness(ofEnergy energy: Double) -> Double {
        -0.691 + 10 * log10(energy)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }
}

/// BS.1770's two filters in a row: a treble boost for the effect of the head,
/// then a low cut. The coefficients are the standard's, for 48 kHz.
private nonisolated struct KWeighting {
    private var shelf = Biquad(
        b0: 1.53512485958697, b1: -2.69169618940638, b2: 1.19839281085285,
        a1: -1.69065929318241, a2: 0.73248077421585
    )
    private var lowCut = Biquad(b0: 1, b1: -2, b2: 1, a1: -1.99004745483398, a2: 0.99007225036621)

    mutating func process(_ input: Double) -> Double {
        lowCut.process(shelf.process(input))
    }
}

private nonisolated struct Biquad {
    let b0: Double
    let b1: Double
    let b2: Double
    let a1: Double
    let a2: Double
    private var z1 = 0.0
    private var z2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0
        self.b1 = b1
        self.b2 = b2
        self.a1 = a1
        self.a2 = a2
    }

    mutating func process(_ input: Double) -> Double {
        let output = b0 * input + z1
        z1 = b1 * input - a1 * output + z2
        z2 = b2 * input - a2 * output
        return output
    }
}
