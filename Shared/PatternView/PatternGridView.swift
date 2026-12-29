import SwiftUI
import OpenMPTKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The vertical tracker grid.
struct PatternGridView: View {
    let info: ModuleInfo
    let subsong: Int
    @Environment(PlayerSession.self) private var player

    var body: some View {
        CanvasView {
            PatternGridDrawing(info: info, subsong: subsong, player: player)
        } update: { drawing in
            drawing.update(info: info, subsong: subsong)
        }
    }
}

final class PatternGridDrawing: CanvasDrawing {
    private var info: ModuleInfo
    private var subsong: Int
    private let player: PlayerSession
    private var rows: TrackerRows
    private var cells: TimelineCellCache
    private var rowNumbers: [Int: TimelineCellCache.Text] = [:]
    private var currentRowNumbers: [Int: TimelineCellCache.Text] = [:]
    private var drawnPosition: Position?

    private static let rowHeight: CGFloat = 18
    private static let rowsAbove = 3
    nonisolated static let rowNumWidth: CGFloat = 28
    private static let cellPadding: CGFloat = 10
    private static let cellGap: CGFloat = 6
    private static let font = PlatformFont.patternCell(size: 12)
    private static let charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
    /// From the top of a row. AppKit rounds the ascender when it draws strings too.
    private static let baselineOffset = (rowHeight - font.pointSize) / 2 - 1 + font.ascender.rounded()
    private static let emptyField = TimelineCellCache.text("---", font: font, color: SemanticColors.cellEmpty.drawingColor)
    private static let emptyInstrument = TimelineCellCache.text("--", font: font, color: SemanticColors.cellEmpty.drawingColor)

    init(info: ModuleInfo, subsong: Int, player: PlayerSession) {
        self.info = info
        self.subsong = subsong
        self.player = player
        cells = TimelineCellCache(info: info, font: Self.font)
        rows = TrackerRows(timeline: info.timeline(subsong: subsong))
    }

    func update(info: ModuleInfo, subsong: Int) {
        guard info !== self.info || subsong != self.subsong else {
            return
        }
        if info !== self.info {
            cells = TimelineCellCache(info: info, font: Self.font)
        }
        self.info = info
        self.subsong = subsong
        rows = TrackerRows(timeline: info.timeline(subsong: subsong))
    }

    var isAnimating: Bool { true }
    var isOpaque: Bool { true }
    var isScrollable: Bool { false }
    var accessibility: CanvasAccessibility? { nil }

    func prepareFrame() -> Bool {
        player.updatePlaybackState()
        return playerPosition != drawnPosition
    }

    func scroll(by distance: CGFloat) {}

    func draw(in ctx: CGContext, bounds: CGRect) {
        ctx.setFillColor(Colors.background)
        ctx.fill(bounds)

        let position = playerPosition
        drawnPosition = position
        rows.setPosition(order: position.order, pattern: position.pattern, row: position.row)

        let rowHeight = Self.rowHeight
        let totalRows = Int(ceil(bounds.height / rowHeight)) + 1
        let channelCount = info.numChannels
        let channelWidth = (bounds.width - Self.rowNumWidth) / CGFloat(channelCount)
        let sampleX = 3 * Self.charWidth + Self.cellGap
        let effectX = sampleX + 2 * Self.charWidth + Self.cellGap

        for i in 0..<totalRows {
            let isCurrent = i == Self.rowsAbove
            let y = CGFloat(i) * rowHeight
            let songRow = rows.row(at: i - Self.rowsAbove)

            if let songRow, songRow.isShaded {
                ctx.setFillColor(Colors.patternShade)
                ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: rowHeight))
            }

            if isCurrent {
                ctx.setFillColor(Colors.playingRow)
                ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: rowHeight))
            }

            guard let songRow, songRow.row < info.rowsInPattern(songRow.pattern) else {
                continue
            }
            let baseline = y + Self.baselineOffset
            rowNumber(songRow.row, isCurrent: isCurrent).draw(at: CGPoint(x: 4, y: baseline), in: ctx)

            for channel in 0..<channelCount {
                let channelX = Self.rowNumWidth + CGFloat(channel) * channelWidth
                if channel > 0 {
                    ctx.setFillColor(Colors.divider)
                    ctx.fill(CGRect(x: channelX, y: y, width: 0.5, height: rowHeight))
                }

                let cell = cells.cell(pattern: songRow.pattern, row: songRow.row, channel: channel)
                let x = channelX + Self.cellPadding
                (cell?.note ?? Self.emptyField).draw(at: CGPoint(x: x, y: baseline), in: ctx)
                (cell?.instrument ?? Self.emptyInstrument).draw(at: CGPoint(x: x + sampleX, y: baseline), in: ctx)
                (cell?.effect ?? Self.emptyField).draw(at: CGPoint(x: x + effectX, y: baseline), in: ctx)
            }
        }

        // Playhead line at top of current row highlight
        ctx.setFillColor(Colors.playhead)
        ctx.fill(CGRect(x: 0, y: CGFloat(Self.rowsAbove) * rowHeight, width: bounds.width, height: 1))
    }
}

// MARK: - Private

private extension PatternGridDrawing {
    struct Position: Equatable {
        let order: Int
        let pattern: Int
        let row: Int
    }

    /// Colors as `CGColor`, converted once.
    enum Colors {
        static let background = SemanticColors.bg.drawingColor.cgColor
        static let patternShade = SemanticColors.patternShade.drawingColor.cgColor
        static let playingRow = GlassMaterials.accentBase.drawingColor.cgColor
        static let divider = SemanticColors.divider.drawingColor.cgColor
        static let playhead = SemanticColors.accent.drawingColor.withAlphaComponent(0.5).cgColor
    }

    var playerPosition: Position {
        Position(order: player.orderIndex, pattern: player.patternIndex, row: player.rowIndex)
    }

    /// Typeset on first use.
    func rowNumber(_ row: Int, isCurrent: Bool) -> TimelineCellCache.Text {
        if let cached = isCurrent ? currentRowNumbers[row] : rowNumbers[row] {
            return cached
        }
        let color = isCurrent ? SemanticColors.accent : SemanticColors.textTertiary
        let text = TimelineCellCache.text(String(format: "%02X", row), font: Self.font, color: color.drawingColor)
        if isCurrent {
            currentRowNumbers[row] = text
        } else {
            rowNumbers[row] = text
        }
        return text
    }
}
