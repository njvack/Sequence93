import OpenMPTKit

/// What the tracker grid shows around the playing row: the song's rows in
/// the order they play, running from one pattern straight into the next.
struct TrackerRows {
    struct Row: Equatable {
        let pattern: Int
        let row: Int
        /// Whether to shade the row, to tell one pattern from the next.
        let isShaded: Bool
    }

    private let rows: [SongTimeline.Row]
    private let isAlternateOrder: [Bool]
    private var current = Row(pattern: 0, row: 0, isShaded: false)
    /// The playing row's index in `rows`. `nil` if the timeline doesn't have
    /// it, which happens when a song is too complex to work out in advance.
    private var currentIndex: Int?

    init(timeline: SongTimeline?) {
        rows = timeline?.rows ?? []
        isAlternateOrder = TimelineLayout.alternateOrderRuns(rows)
    }

    mutating func setPosition(order: Int, pattern: Int, row: Int) {
        currentIndex = TimelineLayout.index(in: rows, order: order, row: row, hint: currentIndex)
        current = Row(pattern: pattern, row: row, isShaded: false)
    }

    /// The row `offset` rows after the playing one (before it, if negative).
    /// `nil` past either end of the song.
    ///
    /// If the playing row isn't in the timeline, the rows are those of the
    /// playing pattern, and the caller checks where that ends.
    func row(at offset: Int) -> Row? {
        guard let currentIndex else {
            let row = current.row + offset
            return row >= 0 ? Row(pattern: current.pattern, row: row, isShaded: false) : nil
        }
        let index = currentIndex + offset
        guard rows.indices.contains(index) else {
            return nil
        }
        return Row(pattern: rows[index].pattern, row: rows[index].row, isShaded: isAlternateOrder[index])
    }
}
