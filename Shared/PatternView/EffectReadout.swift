import OpenMPTKit

/// The effect to show for one channel: the one on the playing row, or else
/// the last one used on the note that's playing, so it stays readable.
nonisolated struct EffectReadout: Equatable {
    let text: String
    /// Whether it's on the playing row.
    let isCurrent: Bool

    /// `nil` if the note has had no effect.
    ///
    /// - Parameter cell: The channel's cell on a row of the playing pattern.
    init?(row: Int, cell: (Int) -> PatternCell) {
        guard row >= 0 else {
            return nil
        }
        for candidate in stride(from: row, through: 0, by: -1) {
            let cell = cell(candidate)
            if let text = Self.text(for: cell) {
                self.text = text
                isCurrent = candidate == row
                return
            }
            if cell.note != nil {
                return nil
            }
        }
        return nil
    }

    init?(info: ModuleInfo, pattern: Int, row: Int, channel: Int) {
        self.init(row: row) { info.cell(pattern: pattern, row: $0, channel: channel) }
    }

    private static func text(for cell: PatternCell) -> String? {
        if let label = cell.effect?.label {
            return label
        }
        // Many notes set a volume in the volume column; that's not news.
        if case .setVolume = cell.volumeEffect {
            return nil
        }
        return cell.volumeEffect?.label
    }
}
