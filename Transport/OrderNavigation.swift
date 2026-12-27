/// Finds the order to jump to. Order lists can contain separators and
/// end-of-song markers, whose pattern is negative or out of range; those are
/// skipped.
nonisolated struct OrderNavigation {
    let orders: [Int]
    let patternCount: Int

    /// Going back from later than this row restarts the order, like a CD
    /// player's back button.
    private static let restartRow = 2

    func next(after order: Int) -> Int? {
        orders.indices.first { $0 > order && isPlayable($0) }
    }

    /// The order to start from when going back from `row` of `order`.
    func previous(from order: Int, row: Int) -> Int {
        if row > Self.restartRow {
            return order
        }
        return orders.indices.last { $0 < order && isPlayable($0) } ?? order
    }

    private func isPlayable(_ order: Int) -> Bool {
        (0..<patternCount).contains(orders[order])
    }
}
