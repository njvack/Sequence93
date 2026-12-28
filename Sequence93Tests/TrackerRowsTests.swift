import OpenMPTKit
import Testing
@testable import Sequence93

@MainActor
struct TrackerRowsTests {
    /// Two rows each of orders 0, 1 and 2, playing patterns 5, 7 and 7.
    private let timeline = SongTimeline(
        rows: [(0, 5, 0), (0, 5, 1), (1, 7, 0), (1, 7, 1), (2, 7, 0), (2, 7, 1)].enumerated().map { index, row in
            SongTimeline.Row(order: row.0, pattern: row.1, row: row.2, startSeconds: Double(index))
        },
        loopStartIndex: 0,
        durationSeconds: 6
    )

    @Test func runsIntoNeighboringPatterns() {
        var rows = TrackerRows(timeline: timeline)
        rows.setPosition(order: 1, pattern: 7, row: 0)
        #expect(rows.row(at: -1) == .init(pattern: 5, row: 1, isShaded: false))
        #expect(rows.row(at: 0) == .init(pattern: 7, row: 0, isShaded: true))
        #expect(rows.row(at: 1) == .init(pattern: 7, row: 1, isShaded: true))
    }

    @Test func shadingChangesWhenAPatternRepeats() {
        var rows = TrackerRows(timeline: timeline)
        rows.setPosition(order: 1, pattern: 7, row: 1)
        #expect(rows.row(at: 0)?.isShaded == true)
        #expect(rows.row(at: 1) == .init(pattern: 7, row: 0, isShaded: false))
    }

    @Test func stopsAtTheEndsOfTheSong() {
        var rows = TrackerRows(timeline: timeline)
        rows.setPosition(order: 0, pattern: 5, row: 0)
        #expect(rows.row(at: -1) == nil)
        rows.setPosition(order: 2, pattern: 7, row: 1)
        #expect(rows.row(at: 1) == nil)
    }

    @Test func showsThePlayingPatternWhenTheTimelineLacksIt() {
        var rows = TrackerRows(timeline: timeline)
        rows.setPosition(order: 9, pattern: 3, row: 1)
        #expect(rows.row(at: -2) == nil)
        #expect(rows.row(at: -1) == .init(pattern: 3, row: 0, isShaded: false))
        #expect(rows.row(at: 4) == .init(pattern: 3, row: 5, isShaded: false))
    }
}
