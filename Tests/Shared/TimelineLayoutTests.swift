import CoreGraphics
import Foundation
import OpenMPTKit
import Testing
@testable import Sequence93

private func rows(_ positions: [(order: Int, row: Int)]) -> [SongTimeline.Row] {
    positions.enumerated().map { i, p in
        SongTimeline.Row(order: p.order, pattern: p.order, row: p.row, startSeconds: Double(i))
    }
}

/// The layout runs on the main actor, like the rest of the app.
@MainActor
struct TimelineLayoutTests {
    // MARK: - Metrics

    @Test func fewChannelsGetTallStackedLanes() {
        let m = TimelineLayout.metrics(channelCount: 4, availableHeight: 600, zoom: 1, advancePerPoint: 0.6)
        #expect(m.laneHeight == TimelineLayout.maxLaneHeight)
        #expect(m.isStacked)
        #expect(m.fontSize == 15)
        #expect(m.showsText)
        #expect(m.contentHeight == 4 * TimelineLayout.maxLaneHeight)
    }

    @Test func manyChannelsGetShortSingleLineLanes() {
        let m = TimelineLayout.metrics(channelCount: 32, availableHeight: 640, zoom: 1, advancePerPoint: 0.6)
        #expect(m.laneHeight == 20)
        #expect(!m.isStacked)
        #expect(m.contentHeight == 640)
    }

    @Test func lanesStopShrinkingAndOverflow() {
        let m = TimelineLayout.metrics(channelCount: 64, availableHeight: 500, zoom: 1, advancePerPoint: 0.6)
        #expect(m.laneHeight == TimelineLayout.minLaneHeight)
        #expect(m.contentHeight > 500)
    }

    @Test func zoomScalesColumnsAndHidesTextWhenNarrow() {
        let normal = TimelineLayout.metrics(channelCount: 4, availableHeight: 600, zoom: 1, advancePerPoint: 0.6)
        let wide = TimelineLayout.metrics(channelCount: 4, availableHeight: 600, zoom: 2, advancePerPoint: 0.6)
        let narrow = TimelineLayout.metrics(channelCount: 4, availableHeight: 600, zoom: 0.25, advancePerPoint: 0.6)
        #expect(wide.columnWidth > normal.columnWidth)
        #expect(!narrow.showsText)
        #expect(narrow.columnWidth >= 2)
    }

    @Test func zoomStepsStayInRange() {
        var zoom = TimelineLayout.defaultZoom
        for _ in 0..<20 { zoom = TimelineLayout.zoomedIn(from: zoom) }
        #expect(zoom == TimelineLayout.zoomRange.upperBound)
        for _ in 0..<40 { zoom = TimelineLayout.zoomedOut(from: zoom) }
        #expect(zoom == TimelineLayout.zoomRange.lowerBound)
    }

    // MARK: - Playhead

    @Test func indexFollowsHintThroughRepeatedRows() {
        // Rows 0–1 of order 0 play twice (a pattern loop), then row 2.
        let timeline = rows([(0, 0), (0, 1), (0, 0), (0, 1), (0, 2)])
        #expect(TimelineLayout.index(in: timeline, order: 0, row: 1, hint: nil) == 1)
        #expect(TimelineLayout.index(in: timeline, order: 0, row: 0, hint: 1) == 2)
        #expect(TimelineLayout.index(in: timeline, order: 0, row: 1, hint: 2) == 3)
        #expect(TimelineLayout.index(in: timeline, order: 0, row: 2, hint: 3) == 4)
    }

    @Test func indexFallsBackToFirstOccurrenceAfterSeekOrLoop() {
        let timeline = rows([(0, 0), (0, 1), (1, 0), (1, 1)])
        // Song looped back to the top: the hint (3) is past it.
        #expect(TimelineLayout.index(in: timeline, order: 0, row: 0, hint: 3) == 0)
        #expect(TimelineLayout.index(in: timeline, order: 5, row: 0, hint: 0) == nil)
        #expect(TimelineLayout.index(in: timeline, order: 1, row: 1, hint: 99) == 3)
    }

    @Test func rowFractionComesFromTicks() {
        #expect(TimelineLayout.rowFraction(tick: 0, tickProgress: 0, ticksPerRow: 6) == 0)
        #expect(TimelineLayout.rowFraction(tick: 3, tickProgress: 0, ticksPerRow: 6) == 0.5)
        #expect(TimelineLayout.rowFraction(tick: 5, tickProgress: 1, ticksPerRow: 6) < 1)
        #expect(TimelineLayout.rowFraction(tick: 2, tickProgress: 0.5, ticksPerRow: 0) == 0)
    }

    // MARK: - Columns

    @Test func playingColumnSitsAtThePlayhead() {
        let position = TimelineLayout.Position(index: 10, fraction: 0.5)
        #expect(TimelineLayout.columnX(10, position: position, playheadX: 300, columnWidth: 20) == 290)
        #expect(TimelineLayout.columnX(11, position: position, playheadX: 300, columnWidth: 20) == 310)
    }

    @Test func visibleColumnsCoverTheViewAndClamp() {
        let position = TimelineLayout.Position(index: 10, fraction: 0)
        // 100 pt left of the playhead is 5 columns, 200 pt right is 10.
        let range = TimelineLayout.visibleColumns(rowCount: 100, position: position, playheadX: 300, columnWidth: 20, minX: 200, maxX: 500)
        #expect(range == 5..<20)
        let start = TimelineLayout.visibleColumns(rowCount: 100, position: .init(index: 0, fraction: 0), playheadX: 300, columnWidth: 20, minX: 200, maxX: 500)
        #expect(start == 0..<10)
        let end = TimelineLayout.visibleColumns(rowCount: 12, position: position, playheadX: 300, columnWidth: 20, minX: 200, maxX: 500)
        #expect(end == 5..<12)
        #expect(TimelineLayout.visibleColumns(rowCount: 0, position: position, playheadX: 300, columnWidth: 20, minX: 200, maxX: 500).isEmpty)
    }

    // MARK: - Orders

    @Test func orderRunsAlternate() {
        let timeline = rows([(0, 0), (0, 1), (1, 0), (2, 0), (2, 1), (0, 0)])
        #expect(TimelineLayout.alternateOrderRuns(timeline) == [false, false, true, false, false, true])
        #expect(TimelineLayout.startsOrder(0, in: timeline))
        #expect(!TimelineLayout.startsOrder(1, in: timeline))
        #expect(TimelineLayout.startsOrder(2, in: timeline))
    }

    // MARK: - Layout preference

    @Test func automaticLayoutPicksTimelineForManyChannels() {
        #expect(!PatternLayoutPreference.automatic.showsTimeline(channelCount: 4))
        #expect(!PatternLayoutPreference.automatic.showsTimeline(channelCount: 8))
        #expect(PatternLayoutPreference.automatic.showsTimeline(channelCount: 9))
        #expect(PatternLayoutPreference.timeline.showsTimeline(channelCount: 4))
        #expect(!PatternLayoutPreference.tracker.showsTimeline(channelCount: 64))
    }

    // MARK: - Gutter

    @Test func tallLanesPutTheScopeBelowTheText() throws {
        let gutter = TimelineLayout.gutter(laneHeight: 100, showsScopes: true, showsMeters: true)
        let scope = try #require(gutter.scope)
        let meter = try #require(gutter.meter)
        #expect(gutter.hasTwoLines)
        #expect(!gutter.isScopeBehindText)
        #expect(scope.minY > TimelineLayout.gutterBaselines.second)
        #expect(scope.maxY < 100)
        #expect(scope.maxX < meter.minX)
    }

    @Test func shortLanesPutTheScopeBehindTheText() {
        let twoLines = TimelineLayout.gutter(laneHeight: 40, showsScopes: true, showsMeters: true)
        #expect(twoLines.hasTwoLines)
        #expect(twoLines.isScopeBehindText)
        let oneLine = TimelineLayout.gutter(laneHeight: TimelineLayout.minLaneHeight, showsScopes: true, showsMeters: true)
        #expect(!oneLine.hasTwoLines)
        #expect(oneLine.isScopeBehindText)
        #expect((oneLine.scope?.height ?? 0) > 0)
    }

    @Test func hiddenVisualsLeaveRoomForText() {
        let shown = TimelineLayout.gutter(laneHeight: 20, showsScopes: true, showsMeters: true)
        let hidden = TimelineLayout.gutter(laneHeight: 20, showsScopes: false, showsMeters: false)
        #expect(hidden.scope == nil)
        #expect(hidden.meter == nil)
        #expect(hidden.contentMaxX > shown.contentMaxX)
    }
}
