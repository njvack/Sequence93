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

    private static let rowHeight: CGFloat = 18
    private static let rowsAbove = 3
    private static let fontSize: CGFloat = 12
    nonisolated static let rowNumWidth: CGFloat = 28
    private static let cellPadding: CGFloat = 10
    private static let cellGap: CGFloat = 6

    init(info: ModuleInfo, subsong: Int, player: PlayerSession) {
        self.info = info
        self.subsong = subsong
        self.player = player
        rows = TrackerRows(timeline: info.timeline(subsong: subsong))
    }

    func update(info: ModuleInfo, subsong: Int) {
        guard info !== self.info || subsong != self.subsong else {
            return
        }
        self.info = info
        self.subsong = subsong
        rows = TrackerRows(timeline: info.timeline(subsong: subsong))
    }

    var isAnimating: Bool { true }
    var isOpaque: Bool { true }
    var isScrollable: Bool { false }
    var accessibility: CanvasAccessibility? { nil }

    func prepareFrame() {
        player.updatePlaybackState()
    }

    func scroll(by distance: CGFloat) {}

    func draw(in ctx: CGContext, bounds: CGRect) {
        let font = PlatformFont.patternCell(size: Self.fontSize)

        ctx.setFillColor(PlatformColor(SemanticColors.bg).cgColor)
        ctx.fill(bounds)

        rows.setPosition(order: player.orderIndex, pattern: player.patternIndex, row: player.rowIndex)

        let rowHeight = Self.rowHeight
        let rowsAbove = Self.rowsAbove
        let totalRows = Int(ceil(bounds.height / rowHeight)) + 1
        let channelCount = info.numChannels

        let charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
        let noteWidth = 3 * charWidth
        let sampleWidth = 2 * charWidth
        let gap = Self.cellGap

        let contentWidth = bounds.width - Self.rowNumWidth
        let channelWidth = contentWidth / CGFloat(channelCount)

        for i in 0..<totalRows {
            let isCurrent = i == rowsAbove
            let y = CGFloat(i) * rowHeight
            let songRow = rows.row(at: i - rowsAbove)

            if let songRow, songRow.isShaded {
                ctx.setFillColor(PlatformColor(SemanticColors.patternShade).cgColor)
                ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: rowHeight))
            }

            if isCurrent {
                ctx.setFillColor(PlatformColor(GlassMaterials.accentBase).cgColor)
                ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: rowHeight))
            }

            let textY = y + (rowHeight - font.pointSize) / 2 - 1

            guard let songRow, songRow.row < info.rowsInPattern(songRow.pattern) else {
                continue
            }
            let row = songRow.row

            // Row number
            let rowNumStr = String(format: "%02X", row)
            let rowNumColor = isCurrent
                ? PlatformColor(SemanticColors.accent)
                : PlatformColor(SemanticColors.textTertiary)
            NSAttributedString(string: rowNumStr, attributes: [.font: font, .foregroundColor: rowNumColor])
                .draw(at: CGPoint(x: 4, y: textY))

            for ch in 0..<channelCount {
                let cellX = Self.rowNumWidth + CGFloat(ch) * channelWidth + Self.cellPadding

                // Channel separator
                if ch > 0 {
                    ctx.setFillColor(PlatformColor(SemanticColors.divider).cgColor)
                    ctx.fill(CGRect(
                        x: Self.rowNumWidth + CGFloat(ch) * channelWidth,
                        y: y, width: 0.5, height: rowHeight
                    ))
                }

                // Note
                let noteStr = info.cellFormatted(pattern: songRow.pattern, row: row, channel: ch, field: .note)
                    .trimmingCharacters(in: .whitespaces)
                let noteEmpty = noteStr.isEmpty || noteStr == "..."
                let noteColor = noteEmpty ? PlatformColor(SemanticColors.cellEmpty) : PlatformColor(SemanticColors.cellNote)
                NSAttributedString(
                    string: noteEmpty ? "---" : noteStr,
                    attributes: [.font: font, .foregroundColor: noteColor]
                ).draw(at: CGPoint(x: cellX, y: textY))

                // Sample/instrument number
                let sampleStr = info.cellFormatted(pattern: songRow.pattern, row: row, channel: ch, field: .instrument)
                    .trimmingCharacters(in: .whitespaces)
                let sampleEmpty = sampleStr.isEmpty || sampleStr == ".."
                let sampleColor = sampleEmpty ? PlatformColor(SemanticColors.cellEmpty) : PlatformColor(SemanticColors.cellSample)
                NSAttributedString(
                    string: sampleEmpty ? "--" : sampleStr,
                    attributes: [.font: font, .foregroundColor: sampleColor]
                ).draw(at: CGPoint(x: cellX + noteWidth + gap, y: textY))

                // Effect + parameter
                let effectStr = info.cellFormatted(pattern: songRow.pattern, row: row, channel: ch, field: .effect)
                    .trimmingCharacters(in: .whitespaces)
                let paramStr = info.cellFormatted(pattern: songRow.pattern, row: row, channel: ch, field: .parameter)
                    .trimmingCharacters(in: .whitespaces)
                let effectEmpty = effectStr.isEmpty || effectStr == "."
                let effectDisplay = effectEmpty ? "---" : "\(effectStr)\(paramStr)"
                let effectColor = effectEmpty ? PlatformColor(SemanticColors.cellEmpty) : PlatformColor(SemanticColors.cellEffect)
                NSAttributedString(
                    string: effectDisplay,
                    attributes: [.font: font, .foregroundColor: effectColor]
                ).draw(at: CGPoint(x: cellX + noteWidth + gap + sampleWidth + gap, y: textY))
            }
        }

        // Playhead line at top of current row highlight
        let playheadY = CGFloat(rowsAbove) * rowHeight
        ctx.setFillColor(PlatformColor(SemanticColors.accent).withAlphaComponent(0.5).cgColor)
        ctx.fill(CGRect(x: 0, y: playheadY, width: bounds.width, height: 1))
    }
}
