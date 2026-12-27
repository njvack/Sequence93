import Foundation
import OpenMPTKit

/// Layout math for the timeline pattern view: lane and column sizes, where
/// the playhead is in the song, and which columns are on screen.
///
/// Pure functions of their inputs, so they're tested without a view. The
/// view measures its font and passes the character advance in.
enum TimelineLayout {
    /// Lane height, font and column width for one view size and zoom.
    struct Metrics: Equatable {
        let laneHeight: CGFloat
        /// Tall lanes show a cell as three stacked lines (note, instrument,
        /// effect); short ones show the note only.
        let isStacked: Bool
        let fontSize: CGFloat
        let columnWidth: CGFloat
        /// Whether a column is wide enough for three characters of text.
        let showsText: Bool
        /// Height of all lanes together; more than the view's when they
        /// don't fit at the minimum lane height.
        let contentHeight: CGFloat
    }

    /// A point in the timeline: a row index plus how far through that row.
    struct Position: Equatable {
        let index: Int
        /// 0..<1 through the row.
        let fraction: Double

        var value: Double { Double(index) + fraction }
    }

    static let gutterWidth: CGFloat = 176
    static let rulerHeight: CGFloat = 28
    /// Where the playhead sits, as a fraction of the lane area's width.
    static let playheadFraction: CGFloat = 0.3
    static let minLaneHeight: CGFloat = 14
    static let maxLaneHeight: CGFloat = 120
    static let minStackedLaneHeight: CGFloat = 40
    static let columnPadding: CGFloat = 8

    static let zoomRange: ClosedRange<Double> = 0.25...2.5
    static let zoomStep = 1.25
    static let defaultZoom = 1.0
    static let zoomStorageKey = "timelineZoom"

    /// Above this many channels, the automatic layout preference picks the
    /// timeline over the tracker grid.
    static let automaticTimelineChannelThreshold = 8

    // MARK: - Metrics

    /// - Parameters:
    ///   - availableHeight: Height for lanes (the view minus the ruler).
    ///   - advancePerPoint: A monospaced character's advance per point of
    ///     font size (about 0.6 for SF Mono).
    static func metrics(channelCount: Int, availableHeight: CGFloat, zoom: Double, advancePerPoint: CGFloat) -> Metrics {
        let channels = CGFloat(max(channelCount, 1))
        let laneHeight = min(max((availableHeight / channels).rounded(.down), minLaneHeight), maxLaneHeight)
        let isStacked = laneHeight >= minStackedLaneHeight
        let fontSize = isStacked
            ? min(max((laneHeight * 0.2).rounded(), 10), 15)
            : min(max((laneHeight * 0.68).rounded(), 9), 11)
        let textWidth = 3 * fontSize * advancePerPoint
        let clampedZoom = min(max(zoom, zoomRange.lowerBound), zoomRange.upperBound)
        let columnWidth = ((textWidth + columnPadding) * CGFloat(clampedZoom)).rounded()
        return Metrics(
            laneHeight: laneHeight,
            isStacked: isStacked,
            fontSize: fontSize,
            columnWidth: max(columnWidth, 2),
            showsText: columnWidth >= textWidth + 2,
            contentHeight: laneHeight * channels
        )
    }

    static func zoomedIn(from zoom: Double) -> Double {
        min(zoom * zoomStep, zoomRange.upperBound)
    }

    static func zoomedOut(from zoom: Double) -> Double {
        max(zoom / zoomStep, zoomRange.lowerBound)
    }

    // MARK: - Playhead

    /// Index into `rows` of the row at `order`/`row`.
    ///
    /// The same order and row can appear more than once (pattern loops, a
    /// song looping back), so this first looks a few rows ahead of `hint`,
    /// the index found last frame, which follows normal playback. Otherwise
    /// (a seek, or the song looping) it takes the first occurrence.
    static func index(in rows: [SongTimeline.Row], order: Int, row: Int, hint: Int?) -> Int? {
        if let hint, hint >= 0 {
            let end = min(hint + 8, rows.count)
            if hint < end, let found = rows[hint..<end].firstIndex(where: { $0.order == order && $0.row == row }) {
                return found
            }
        }
        return rows.firstIndex { $0.order == order && $0.row == row }
    }

    /// How far through the current row playback is, from tick state.
    static func rowFraction(tick: Int, tickProgress: Double, ticksPerRow: Int) -> Double {
        guard ticksPerRow > 0 else {
            return 0
        }
        let fraction = (Double(tick) + tickProgress) / Double(ticksPerRow)
        return min(max(fraction, 0), 0.999)
    }

    // MARK: - Columns

    /// X of the left edge of column `index`.
    static func columnX(_ index: Int, position: Position, playheadX: CGFloat, columnWidth: CGFloat) -> CGFloat {
        playheadX + CGFloat(Double(index) - position.value) * columnWidth
    }

    /// The columns that overlap `minX..<maxX`, clamped to `0..<rowCount`.
    static func visibleColumns(rowCount: Int, position: Position, playheadX: CGFloat, columnWidth: CGFloat, minX: CGFloat, maxX: CGFloat) -> Range<Int> {
        guard rowCount > 0, columnWidth > 0 else {
            return 0..<0
        }
        let first = Int((position.value + Double((minX - playheadX) / columnWidth)).rounded(.down))
        let last = Int((position.value + Double((maxX - playheadX) / columnWidth)).rounded(.up))
        let lower = min(max(first, 0), rowCount)
        let upper = min(max(last, lower), rowCount)
        return lower..<upper
    }

    // MARK: - Orders

    /// Whether row `index` starts a new order (the first row, or the order
    /// changed since the previous row).
    static func startsOrder(_ index: Int, in rows: [SongTimeline.Row]) -> Bool {
        index == 0 || rows[index].order != rows[index - 1].order
    }

    /// For each row, whether it's in an odd-numbered run of one order, for
    /// alternating background tints.
    static func alternateOrderRuns(_ rows: [SongTimeline.Row]) -> [Bool] {
        var result: [Bool] = []
        result.reserveCapacity(rows.count)
        var odd = false
        for index in rows.indices {
            if index > 0, startsOrder(index, in: rows) {
                odd.toggle()
            }
            result.append(odd)
        }
        return result
    }
}
