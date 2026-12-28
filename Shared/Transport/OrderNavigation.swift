import OpenMPTKit

/// Finds the order to jump to, among those the song plays. That leaves out
/// separators, end-of-song markers and the orders of other subsongs.
nonisolated struct OrderNavigation {
    /// Where the song first enters an order. Usually row 0, but a pattern
    /// break can lead into the middle of a pattern.
    struct Start: Equatable {
        let order: Int
        let row: Int
    }

    /// Sorted by order.
    let starts: [Start]

    /// Going back from later than this many rows into an order restarts it,
    /// like a CD player's back button.
    private static let restartRows = 2

    init(rows: [SongTimeline.Row]) {
        var firstRows: [Int: Int] = [:]
        for row in rows where firstRows[row.order] == nil {
            firstRows[row.order] = row.row
        }
        starts = firstRows.map { Start(order: $0.key, row: $0.value) }.sorted { $0.order < $1.order }
    }

    func next(after order: Int) -> Start? {
        starts.first { $0.order > order }
    }

    /// Where to start from when going back from `row` of `order`.
    func previous(from order: Int, row: Int) -> Start? {
        let current = starts.first { $0.order == order }
        if let current, row > current.row + Self.restartRows {
            return current
        }
        return starts.last { $0.order < order } ?? current
    }
}
