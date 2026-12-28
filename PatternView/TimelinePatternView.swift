import AppKit
import CoreText
import OpenMPTKit
import QuartzCore
import SwiftUI

/// The horizontal pattern view: one lane per channel, rows as columns, and
/// the song scrolling right to left past a fixed playhead. Every channel
/// stays on screen, so it suits modules with too many channels for the
/// vertical tracker grid.
struct TimelinePatternView: NSViewRepresentable {
    let info: ModuleInfo
    let subsong: Int
    let zoom: Double
    /// By 1-based sample number.
    let waveforms: [Int: [Float]]
    let showsScopes: Bool
    let showsMeters: Bool
    @Environment(PlayerSession.self) private var player

    func makeNSView(context: Context) -> TimelinePatternNSView {
        TimelinePatternNSView(info: info, subsong: subsong, player: player, zoom: zoom)
    }

    func updateNSView(_ nsView: TimelinePatternNSView, context: Context) {
        nsView.update(info: info, subsong: subsong, zoom: zoom)
        nsView.updateVisuals(waveforms: waveforms, showsScopes: showsScopes, showsMeters: showsMeters)
    }

    static func dismantleNSView(_ nsView: TimelinePatternNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

final class TimelinePatternNSView: NSView {
    private var info: ModuleInfo
    private var subsong: Int
    private let player: PlayerSession
    private var zoom: Double
    private var timeline: SongTimeline
    private var alternateOrder: [Bool]
    private var rowsPerBeatCache: [Int: Int] = [:]
    private var cells: TimelineCellCache
    private var waveforms: [Int: [Float]] = [:]
    private var showsScopes = false
    private var showsMeters = false
    /// Per channel, for the row in `effectsPosition`.
    private var effects: [EffectReadout?] = []
    private var effectsPosition: (pattern: Int, row: Int)?
    private var labels = Labels(gutterFontSize: 0)
    private var frameLink: CADisplayLink?
    /// Index found last frame; makes repeated rows (pattern loops) resolve
    /// to the pass that's playing.
    private var playheadHint: Int?
    /// Scroll offset of the lanes when they don't all fit.
    private var laneScroll: CGFloat = 0
    private var lastAccessibilityPosition: (order: Int, row: Int)?

    init(info: ModuleInfo, subsong: Int, player: PlayerSession, zoom: Double) {
        self.info = info
        self.subsong = subsong
        self.player = player
        self.zoom = zoom
        timeline = Self.timeline(for: info, subsong: subsong)
        alternateOrder = TimelineLayout.alternateOrderRuns(timeline.rows)
        cells = TimelineCellCache(info: info)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Pattern timeline")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(info: ModuleInfo, subsong: Int, zoom: Double) {
        if info !== self.info || subsong != self.subsong {
            timeline = Self.timeline(for: info, subsong: subsong)
            alternateOrder = TimelineLayout.alternateOrderRuns(timeline.rows)
            playheadHint = nil
        }
        self.subsong = subsong
        if info !== self.info {
            self.info = info
            rowsPerBeatCache = [:]
            cells = TimelineCellCache(info: info)
            laneScroll = 0
            effectsPosition = nil
        }
        if zoom != self.zoom {
            self.zoom = zoom
            needsDisplay = true
        }
    }

    func updateVisuals(waveforms: [Int: [Float]], showsScopes: Bool, showsMeters: Bool) {
        self.waveforms = waveforms
        self.showsScopes = showsScopes
        self.showsMeters = showsMeters
        needsDisplay = true
    }

    func tearDown() {
        frameLink?.invalidate()
        frameLink = nil
    }

    // A view's display link follows whichever screen the window is on.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        tearDown()
        guard window != nil else {
            return
        }
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        frameLink = link
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override func scrollWheel(with event: NSEvent) {
        laneScroll -= event.scrollingDeltaY
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return
        }
        ctx.setFillColor(Colors.background)
        ctx.fill(bounds)

        let laneArea = CGRect(
            x: TimelineLayout.gutterWidth,
            y: TimelineLayout.rulerHeight,
            width: max(bounds.width - TimelineLayout.gutterWidth, 0),
            height: max(bounds.height - TimelineLayout.rulerHeight, 0)
        )
        let metrics = TimelineLayout.metrics(
            channelCount: info.numChannels,
            availableHeight: laneArea.height,
            zoom: zoom,
            advancePerPoint: TimelineCellCache.advancePerPoint
        )
        cells.reset(fontSize: metrics.fontSize)
        let gutterFontSize = min(10, max((metrics.laneHeight * 0.62).rounded(), 8))
        if labels.gutterFontSize != gutterFontSize {
            labels = Labels(gutterFontSize: gutterFontSize)
        }
        laneScroll = min(max(laneScroll, 0), max(metrics.contentHeight - laneArea.height, 0))

        let position = currentPosition()
        let playheadX = laneArea.minX + (laneArea.width * TimelineLayout.playheadFraction).rounded()
        let columns = TimelineLayout.visibleColumns(
            rowCount: timeline.rows.count,
            position: position,
            playheadX: playheadX,
            columnWidth: metrics.columnWidth,
            minX: laneArea.minX,
            maxX: laneArea.maxX
        )
        let layout = Frame(
            ctx: ctx,
            metrics: metrics,
            laneArea: laneArea,
            position: position,
            playheadX: playheadX,
            columns: columns
        )

        drawLanes(layout)
        drawRuler(layout)
        drawGutter(layout)
        drawPlayhead(layout)
        updateAccessibility(position)
    }
}

// MARK: - Private

private extension TimelinePatternNSView {
    /// Everything one `draw(_:)` needs, so the drawing helpers share it.
    struct Frame {
        let ctx: CGContext
        let metrics: TimelineLayout.Metrics
        let laneArea: CGRect
        let position: TimelineLayout.Position
        let playheadX: CGFloat
        let columns: Range<Int>

        func columnX(_ index: Int) -> CGFloat {
            TimelineLayout.columnX(index, position: position, playheadX: playheadX, columnWidth: metrics.columnWidth)
        }

        func laneY(_ channel: Int, scroll: CGFloat) -> CGFloat {
            laneArea.minY + CGFloat(channel) * metrics.laneHeight - scroll
        }
    }

    /// Colors as `CGColor`, converted once.
    enum Colors {
        static let background = NSColor(SemanticColors.bg).cgColor
        static let surface = NSColor(SemanticColors.surface).cgColor
        static let divider = NSColor(SemanticColors.divider).cgColor
        static let accent = NSColor(SemanticColors.accent).cgColor
        static let accentFaint = NSColor(SemanticColors.accent).withAlphaComponent(0.45).cgColor
        static let playingColumn = NSColor(SemanticColors.accent).withAlphaComponent(0.14).cgColor
        static let orderTint = NSColor.white.withAlphaComponent(0.025).cgColor
        static let beatTint = NSColor.white.withAlphaComponent(0.04).cgColor
        static let laneTint = NSColor.white.withAlphaComponent(0.015).cgColor
        static let effectMark = NSColor(SemanticColors.cellEffect).cgColor
        static let noteMark = NSColor(SemanticColors.cellNote).cgColor
        static let meterTrack = NSColor(SemanticColors.divider).cgColor
        static let meterLevel = NSColor(SemanticColors.accent).cgColor
        static let scopes = SemanticColors.channelColors.map { NSColor($0).cgColor }
        /// For scopes with text on top of them.
        static let faintScopes = SemanticColors.channelColors.map { NSColor($0.opacity(0.4)).cgColor }
    }

    /// Ruler and gutter text, typeset on first use and reused, so frames
    /// don't typeset text that hasn't changed.
    final class Labels {
        enum Style: Hashable {
            case rowNumber
            case orderLabel
            case readout
            case channelNumber(Int)
            case sampleName(isPlaying: Bool)
            case effect(isCurrent: Bool)
        }

        private struct Key: Hashable {
            let string: String
            let style: Style
        }

        /// Font size of the channel names and numbers in the gutter.
        let gutterFontSize: CGFloat
        private var entries: [Key: TimelineCellCache.Text] = [:]

        init(gutterFontSize: CGFloat) {
            self.gutterFontSize = gutterFontSize
        }

        func text(_ string: String, _ style: Style) -> TimelineCellCache.Text {
            let key = Key(string: string, style: style)
            if let cached = entries[key] {
                return cached
            }
            // The readout changes every row; don't let a long song grow the cache forever.
            if entries.count > 4096 {
                entries = [:]
            }
            let text = TimelineCellCache.text(string, font: font(for: style), color: color(for: style))
            entries[key] = text
            return text
        }

        private func font(for style: Style) -> NSFont {
            switch style {
            case .rowNumber:
                TimelineCellCache.monospacedFont(size: 9)
            case .orderLabel:
                NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
            case .readout:
                TimelineCellCache.monospacedFont(size: 10)
            case .channelNumber:
                NSFont.monospacedSystemFont(ofSize: gutterFontSize, weight: .bold)
            case .sampleName, .effect:
                TimelineCellCache.monospacedFont(size: gutterFontSize)
            }
        }

        private func color(for style: Style) -> NSColor {
            switch style {
            case .rowNumber:
                NSColor(SemanticColors.textTertiary)
            case .orderLabel, .readout:
                NSColor(SemanticColors.textSecondary)
            case .channelNumber(let channel):
                NSColor(SemanticColors.channel(channel))
            case .sampleName(let isPlaying):
                NSColor(isPlaying ? SemanticColors.textPrimary : SemanticColors.textTertiary)
            case .effect(let isCurrent):
                NSColor(SemanticColors.cellEffect.opacity(isCurrent ? 1 : 0.6))
            }
        }
    }

    static func timeline(for info: ModuleInfo, subsong: Int) -> SongTimeline {
        info.timeline(subsong: subsong) ?? SongTimeline(rows: [], loopStartIndex: nil, durationSeconds: 0)
    }

    @objc func tick() {
        player.updatePlaybackState()
        needsDisplay = true
    }

    func currentPosition() -> TimelineLayout.Position {
        let order: Int
        let row: Int
        var fraction = 0.0
        if let state = player.playbackState {
            order = state.order
            row = state.row
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                fraction = TimelineLayout.rowFraction(tick: state.tick, tickProgress: state.tickProgress, ticksPerRow: state.ticksPerRow)
            }
        } else {
            order = player.orderIndex
            row = player.rowIndex
        }
        let index = TimelineLayout.index(in: timeline.rows, order: order, row: row, hint: playheadHint) ?? playheadHint ?? 0
        playheadHint = index
        return TimelineLayout.Position(index: index, fraction: fraction)
    }

    func rowsPerBeat(in pattern: Int) -> Int {
        if let cached = rowsPerBeatCache[pattern] {
            return cached
        }
        let value = info.rowsPerBeat(in: pattern)
        rowsPerBeatCache[pattern] = value
        return value
    }

    // MARK: - Lanes

    func drawLanes(_ f: Frame) {
        let ctx = f.ctx
        let width = f.metrics.columnWidth
        ctx.saveGState()
        ctx.clip(to: f.laneArea)

        // Column backgrounds: alternating orders, then beats.
        for index in f.columns {
            let x = f.columnX(index)
            let rowInfo = timeline.rows[index]
            if alternateOrder[index] {
                ctx.setFillColor(Colors.orderTint)
                ctx.fill(CGRect(x: x, y: f.laneArea.minY, width: width, height: f.laneArea.height))
            }
            let beat = rowsPerBeat(in: rowInfo.pattern)
            if beat > 0, rowInfo.row % beat == 0 {
                ctx.setFillColor(Colors.beatTint)
                ctx.fill(CGRect(x: x, y: f.laneArea.minY, width: width, height: f.laneArea.height))
            }
        }

        // Lane stripes and separators.
        for channel in visibleChannels(f) {
            let y = f.laneY(channel, scroll: laneScroll)
            if channel % 2 == 0 {
                ctx.setFillColor(Colors.laneTint)
                ctx.fill(CGRect(x: f.laneArea.minX, y: y, width: f.laneArea.width, height: f.metrics.laneHeight))
            }
            ctx.setFillColor(Colors.divider)
            ctx.fill(CGRect(x: f.laneArea.minX, y: y + f.metrics.laneHeight - 0.5, width: f.laneArea.width, height: 0.5))
        }

        // Cells. Rows already played are dimmed.
        let pastAlpha: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.7 : 0.45
        for index in f.columns {
            let x = f.columnX(index)
            let rowInfo = timeline.rows[index]
            ctx.setAlpha(index < f.position.index ? pastAlpha : 1)
            for channel in visibleChannels(f) {
                let y = f.laneY(channel, scroll: laneScroll)
                let cell = cells.cell(pattern: rowInfo.pattern, row: rowInfo.row, channel: channel)
                drawCell(cell, x: x, y: y, f: f)
            }
        }
        ctx.setAlpha(1)

        // Order boundaries.
        ctx.setFillColor(Colors.accentFaint)
        for index in f.columns where TimelineLayout.startsOrder(index, in: timeline.rows) {
            ctx.fill(CGRect(x: f.columnX(index) - 0.75, y: f.laneArea.minY, width: 1.5, height: f.laneArea.height))
        }

        ctx.restoreGState()
    }

    func visibleChannels(_ f: Frame) -> Range<Int> {
        let lane = f.metrics.laneHeight
        let first = Int((laneScroll / lane).rounded(.down))
        let last = Int(((laneScroll + f.laneArea.height) / lane).rounded(.up))
        let lower = min(max(first, 0), info.numChannels)
        return lower..<min(max(last, lower), info.numChannels)
    }

    func drawCell(_ cell: TimelineCellCache.Cell?, x: CGFloat, y: CGFloat, f: Frame) {
        let ctx = f.ctx
        let width = f.metrics.columnWidth
        let lane = f.metrics.laneHeight

        guard f.metrics.showsText else {
            // Too narrow for text: a mark for each note, colored like notes.
            if cell?.note != nil {
                ctx.setFillColor(Colors.noteMark)
                ctx.fill(CGRect(x: x + 0.5, y: y + lane * 0.3, width: max(width - 1, 1), height: lane * 0.4))
            }
            return
        }

        if f.metrics.isStacked {
            let lineHeight = (lane - 8) / 3
            let fields: [(TimelineCellCache.Text?, TimelineCellCache.Text)] = [
                (cell?.note, cells.emptyNote),
                (cell?.instrument, cells.emptyInstrument),
                (cell?.effect, cells.emptyEffect),
            ]
            for (line, (text, empty)) in fields.enumerated() {
                let baseline = y + 4 + lineHeight * CGFloat(line + 1) - (lineHeight - f.metrics.fontSize) / 2 - 2
                draw(text ?? empty, centeredIn: x, width: width, baseline: baseline, ctx: ctx)
            }
        } else {
            let baseline = y + (lane + f.metrics.fontSize * 0.7) / 2
            if let note = cell?.note {
                draw(note, centeredIn: x, width: width, baseline: baseline, ctx: ctx)
            }
            if cell?.effect != nil {
                ctx.setFillColor(Colors.effectMark)
                ctx.fill(CGRect(x: x + width - 4, y: y + 2, width: 2.5, height: 2.5))
            }
        }
    }

    func draw(_ text: TimelineCellCache.Text, centeredIn x: CGFloat, width: CGFloat, baseline: CGFloat, ctx: CGContext) {
        draw(text, at: CGPoint(x: (x + (width - text.width) / 2).rounded(), y: baseline.rounded()), ctx: ctx)
    }

    func draw(_ text: TimelineCellCache.Text, at point: CGPoint, ctx: CGContext) {
        // The view is flipped; CoreText draws upright with a flipped text matrix.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = point
        CTLineDraw(text.line, ctx)
    }

    // MARK: - Ruler

    func drawRuler(_ f: Frame) {
        let ctx = f.ctx
        let ruler = CGRect(x: f.laneArea.minX, y: 0, width: f.laneArea.width, height: TimelineLayout.rulerHeight)
        ctx.setFillColor(Colors.surface)
        ctx.fill(ruler)
        ctx.saveGState()
        ctx.clip(to: ruler)

        // Row numbers, when there's room for them.
        let width = f.metrics.columnWidth
        if width >= 14 {
            for index in f.columns {
                let label = labels.text(String(format: "%02X", timeline.rows[index].row), .rowNumber)
                draw(label, centeredIn: f.columnX(index), width: width, baseline: ruler.maxY - 5, ctx: ctx)
            }
        }

        // Order labels. The label of the order under the left edge sticks
        // there until the next order's label pushes it out.
        let starts = orderStarts(around: f.columns)
        for (n, index) in starts.enumerated() {
            let rowInfo = timeline.rows[index]
            let label = labels.text("Order \(rowInfo.order) · Pattern \(rowInfo.pattern)", .orderLabel)
            var x = max(f.columnX(index), ruler.minX) + 5
            if n + 1 < starts.count {
                x = min(x, f.columnX(starts[n + 1]) - label.width - 10)
            }
            draw(label, at: CGPoint(x: x.rounded(), y: 12), ctx: ctx)
            ctx.setFillColor(Colors.accentFaint)
            ctx.fill(CGRect(x: f.columnX(index) - 0.75, y: 0, width: 1.5, height: ruler.height))
        }
        ctx.restoreGState()

        ctx.setFillColor(Colors.divider)
        ctx.fill(CGRect(x: 0, y: ruler.maxY - 0.5, width: bounds.width, height: 0.5))
    }

    /// Indices of the order starts among `columns`, led by the start of
    /// the order already playing at the first column.
    func orderStarts(around columns: Range<Int>) -> [Int] {
        guard let first = columns.first else {
            return []
        }
        var current = first
        while !TimelineLayout.startsOrder(current, in: timeline.rows) {
            current -= 1
        }
        var starts = [current]
        for index in columns where index != current && TimelineLayout.startsOrder(index, in: timeline.rows) {
            starts.append(index)
        }
        return starts
    }

    // MARK: - Gutter

    func drawGutter(_ f: Frame) {
        let ctx = f.ctx
        let gutter = CGRect(x: 0, y: 0, width: TimelineLayout.gutterWidth, height: bounds.height)
        ctx.setFillColor(Colors.surface)
        ctx.fill(gutter)

        // Position readout in the corner above the lanes.
        if let rowInfo = timeline.rows.indices.contains(f.position.index) ? timeline.rows[f.position.index] : nil {
            let text = labels.text(String(format: "ORD %02X  PAT %02X  ROW %02X", rowInfo.order, rowInfo.pattern, rowInfo.row), .readout)
            draw(text, at: CGPoint(x: 10, y: 18), ctx: ctx)
        }

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: f.laneArea.minY, width: gutter.width, height: f.laneArea.height))
        let state = player.playbackState
        let lane = f.metrics.laneHeight
        let layout = TimelineLayout.gutter(laneHeight: lane, showsScopes: showsScopes, showsMeters: showsMeters)
        if layout.hasTwoLines, timeline.rows.indices.contains(f.position.index) {
            updateEffects(at: timeline.rows[f.position.index])
        }
        for channel in visibleChannels(f) {
            let y = f.laneY(channel, scroll: laneScroll)
            let level = state?.level(ofChannel: channel) ?? 0
            if let scope = layout.scope {
                drawScope(channel: channel, in: scope.offsetBy(dx: 0, dy: y), isFaint: layout.isScopeBehindText, ctx: ctx)
            }
            drawGutterText(channel: channel, y: y, laneHeight: lane, isPlaying: level > 0.01, layout: layout, ctx: ctx)
            if let meter = layout.meter {
                drawMeter(level: level, in: meter.offsetBy(dx: 0, dy: y), ctx: ctx)
            }
            ctx.setFillColor(Colors.divider)
            ctx.fill(CGRect(x: 0, y: y + lane - 0.5, width: gutter.width, height: 0.5))
        }
        ctx.restoreGState()

        ctx.setFillColor(Colors.divider)
        ctx.fill(CGRect(x: gutter.maxX - 0.5, y: 0, width: 0.5, height: bounds.height))
    }

    func drawGutterText(channel: Int, y: CGFloat, laneHeight: CGFloat, isPlaying: Bool, layout: TimelineLayout.Gutter, ctx: CGContext) {
        let left = TimelineLayout.gutterPadding
        let name = sampleName(channel: channel)
        guard layout.hasTwoLines else {
            let baseline = (y + (laneHeight + labels.gutterFontSize * 0.7) / 2).rounded()
            draw(labels.text(String(channel + 1), .channelNumber(channel)), at: CGPoint(x: left, y: baseline), ctx: ctx)
            let nameX = left + 24
            draw(
                labels.text(truncated(name, width: layout.contentMaxX - nameX), .sampleName(isPlaying: isPlaying)),
                at: CGPoint(x: nameX, y: baseline), ctx: ctx
            )
            return
        }

        let firstBaseline = (y + TimelineLayout.gutterBaselines.first).rounded()
        draw(labels.text("CH \(channel + 1)", .channelNumber(channel)), at: CGPoint(x: left, y: firstBaseline), ctx: ctx)
        if effects.indices.contains(channel), let effect = effects[channel] {
            let effectX = left + 42
            draw(
                labels.text(truncated(effect.text, width: layout.contentMaxX - effectX), .effect(isCurrent: effect.isCurrent)),
                at: CGPoint(x: effectX, y: firstBaseline), ctx: ctx
            )
        }
        draw(
            labels.text(truncated(name, width: layout.contentMaxX - left), .sampleName(isPlaying: isPlaying)),
            at: CGPoint(x: left, y: (y + TimelineLayout.gutterBaselines.second).rounded()), ctx: ctx
        )
    }

    func drawScope(channel: Int, in rect: CGRect, isFaint: Bool, ctx: CGContext) {
        let trace = ScopeTrace(
            channel: channel,
            voices: player.isPlaying ? player.playbackState?.voices ?? [] : [],
            waveforms: waveforms,
            pointCount: Int(rect.width)
        )
        let colors = isFaint ? Colors.faintScopes : Colors.scopes
        ctx.setStrokeColor(colors[channel % colors.count])
        ctx.setLineWidth(1)
        ctx.addLines(between: trace.points(in: rect))
        ctx.strokePath()
    }

    /// Upright meters fill from the bottom, flat ones from the left.
    func drawMeter(level: CGFloat, in track: CGRect, ctx: CGContext) {
        ctx.setFillColor(Colors.meterTrack)
        ctx.fill(track)
        ctx.setFillColor(Colors.meterLevel)
        if track.height > track.width {
            ctx.fill(CGRect(x: track.minX, y: track.maxY - track.height * level, width: track.width, height: track.height * level))
        } else {
            ctx.fill(CGRect(x: track.minX, y: track.minY, width: track.width * level, height: track.height))
        }
    }

    /// Reads the pattern once per row rather than once per frame.
    func updateEffects(at row: SongTimeline.Row) {
        if let effectsPosition, effectsPosition == (row.pattern, row.row) {
            return
        }
        effectsPosition = (row.pattern, row.row)
        effects = (0..<info.numChannels).map { channel in
            EffectReadout(info: info, pattern: row.pattern, row: row.row, channel: channel)
        }
    }

    func sampleName(channel: Int) -> String {
        let last = player.lastInstrumentPerChannel
        guard last.indices.contains(channel), let index = last[channel], index > 0 else {
            return "·"
        }
        let names = info.instrumentNames.isEmpty ? info.sampleNames : info.instrumentNames
        guard index - 1 < names.count else {
            return "·"
        }
        let name = names[index - 1].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "sample \(index)" : name
    }

    /// Cut to fit `width` at the gutter's font size.
    func truncated(_ string: String, width: CGFloat) -> String {
        let maxCharacters = max(Int(width / (labels.gutterFontSize * TimelineCellCache.advancePerPoint)), 1)
        return string.count <= maxCharacters ? string : String(string.prefix(maxCharacters - 1)) + "…"
    }

    // MARK: - Playhead

    func drawPlayhead(_ f: Frame) {
        let ctx = f.ctx
        let x = f.playheadX
        let lanesBottom = min(f.laneArea.maxY, f.laneArea.minY + f.metrics.contentHeight - laneScroll)
        let columnLeft = f.columnX(f.position.index)
        ctx.setFillColor(Colors.playingColumn)
        ctx.fill(CGRect(x: columnLeft, y: f.laneArea.minY, width: f.metrics.columnWidth, height: lanesBottom - f.laneArea.minY))
        ctx.setFillColor(Colors.accent)
        ctx.fill(CGRect(x: x - 1, y: 0, width: 2, height: lanesBottom))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - 6, y: 0))
        ctx.addLine(to: CGPoint(x: x + 6, y: 0))
        ctx.addLine(to: CGPoint(x: x, y: 8))
        ctx.closePath()
        ctx.fillPath()
    }

    // MARK: - Accessibility

    func updateAccessibility(_ position: TimelineLayout.Position) {
        guard timeline.rows.indices.contains(position.index) else {
            return
        }
        let rowInfo = timeline.rows[position.index]
        if let last = lastAccessibilityPosition, last.order == rowInfo.order, last.row == rowInfo.row {
            return
        }
        lastAccessibilityPosition = (rowInfo.order, rowInfo.row)
        setAccessibilityValue("Order \(rowInfo.order), row \(rowInfo.row)")
    }
}
