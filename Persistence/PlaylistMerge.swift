import Foundation

/// Combines two edited versions of a list, given the version both came from.
nonisolated struct PlaylistMerge: Hashable, Sendable {
    let songs: [String]
    /// Whether both sides put the same songs in different orders. `theirs` won.
    let isOrderConflict: Bool

    /// What either side added is added, and what either side removed is
    /// removed. Songs keep the order of the side that moved them.
    init(base: [String], ours: [String], theirs: [String]) {
        // The same song can be in a list twice, so tell the copies apart.
        let base = Self.numbered(base)
        let ours = Self.numbered(ours)
        let theirs = Self.numbered(theirs)
        let baseSet = Set(base)
        let oursSet = Set(ours)
        let theirsSet = Set(theirs)
        let removed = baseSet.subtracting(oursSet).union(baseSet.subtracting(theirsSet))

        // The order of the songs that all three have.
        let shared = baseSet.intersection(oursSet).intersection(theirsSet)
        let baseOrder = base.filter(shared.contains)
        let ourOrder = ours.filter(shared.contains)
        let theirOrder = theirs.filter(shared.contains)
        let theyMoved = theirOrder != baseOrder
        isOrderConflict = theyMoved && ourOrder != baseOrder && ourOrder != theirOrder

        let (first, second) = theyMoved ? (theirs, ours) : (ours, theirs)
        var result = first.filter { !removed.contains($0) }
        var present = Set(result)
        // Put the other side's additions after the song they came after.
        var previous: Item?
        for item in second where !removed.contains(item) {
            if present.insert(item).inserted {
                let index = previous.flatMap(result.firstIndex(of:)).map { $0 + 1 } ?? 0
                result.insert(item, at: index)
            }
            previous = item
        }
        songs = result.map(\.song)
    }

    private struct Item: Hashable {
        let song: String
        let number: Int
    }

    private static func numbered(_ songs: [String]) -> [Item] {
        var counts: [String: Int] = [:]
        return songs.map { song in
            counts[song, default: 0] += 1
            return Item(song: song, number: counts[song, default: 0])
        }
    }
}
