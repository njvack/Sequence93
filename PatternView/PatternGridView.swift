import AppKit
import SwiftUI
import OpenMPTKit
import QuartzCore

struct PatternGridView: NSViewRepresentable {
    let module: Module
    @Environment(PlayerSession.self) private var player

    func makeNSView(context: Context) -> PatternGridNSView {
        PatternGridNSView(module: module, player: player)
    }

    func updateNSView(_ nsView: PatternGridNSView, context: Context) {
        nsView.module = module
    }

    static func dismantleNSView(_ nsView: PatternGridNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

final class PatternGridNSView: NSView {
    var module: Module
    var player: PlayerSession
    private var displayLink: CADisplayLink?

    private static let rowHeight: CGFloat = 18
    private static let rowsAbove = 3
    private static let fontSize: CGFloat = 12
    private static let rowNumWidth: CGFloat = 28
    private static let cellPadding: CGFloat = 10
    private static let cellGap: CGFloat = 6

    init(module: Module, player: PlayerSession) {
        self.module = module
        self.player = player
        super.init(frame: .zero)
        setupDisplayLink()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func setupDisplayLink() {
        guard let screen = NSScreen.main else { return }
        displayLink = screen.displayLink(target: self, selector: #selector(tick))
        displayLink?.add(to: .main, forMode: .common)
    }

    func tearDown() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick() {
        player.updatePlaybackState()
        needsDisplay = true
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let font = NSFont(name: "SF Mono", size: Self.fontSize)
            ?? NSFont.monospacedDigitSystemFont(ofSize: Self.fontSize, weight: .medium)

        ctx.setFillColor(NSColor(SemanticColors.bg).cgColor)
        ctx.fill(bounds)

        let patIdx = player.patternIndex
        let totalRowsInPattern = module.rowsInPattern(patIdx)
        guard totalRowsInPattern > 0 else { return }

        let currentRow = player.rowIndex
        let rowHeight = Self.rowHeight
        let rowsAbove = Self.rowsAbove
        let totalRows = Int(ceil(bounds.height / rowHeight)) + 1
        let channelCount = module.numChannels

        let charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
        let noteWidth = 3 * charWidth
        let sampleWidth = 2 * charWidth
        let gap = Self.cellGap

        let contentWidth = bounds.width - Self.rowNumWidth
        let channelWidth = contentWidth / CGFloat(channelCount)

        for i in 0..<totalRows {
            let row = currentRow - rowsAbove + i
            let y = CGFloat(i) * rowHeight

            if row == currentRow {
                ctx.setFillColor(NSColor(GlassMaterials.accentBase).cgColor)
                ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: rowHeight))
            }

            let textY = y + (rowHeight - font.pointSize) / 2 - 1

            guard row >= 0, row < totalRowsInPattern else { continue }

            // Row number
            let rowNumStr = String(format: "%02X", row)
            let rowNumColor = row == currentRow
                ? NSColor(SemanticColors.accent)
                : NSColor(SemanticColors.textTertiary)
            NSAttributedString(string: rowNumStr, attributes: [.font: font, .foregroundColor: rowNumColor])
                .draw(at: NSPoint(x: 4, y: textY))

            for ch in 0..<channelCount {
                let cellX = Self.rowNumWidth + CGFloat(ch) * channelWidth + Self.cellPadding

                // Channel separator
                if ch > 0 {
                    ctx.setFillColor(NSColor(SemanticColors.divider).cgColor)
                    ctx.fill(CGRect(
                        x: Self.rowNumWidth + CGFloat(ch) * channelWidth,
                        y: y, width: 0.5, height: rowHeight
                    ))
                }

                // Note
                let noteStr = module.cellFormatted(pattern: patIdx, row: row, channel: ch, field: .note)
                    .trimmingCharacters(in: .whitespaces)
                let noteEmpty = noteStr.isEmpty || noteStr == "..."
                let noteColor = noteEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellNote)
                NSAttributedString(
                    string: noteEmpty ? "---" : noteStr,
                    attributes: [.font: font, .foregroundColor: noteColor]
                ).draw(at: NSPoint(x: cellX, y: textY))

                // Sample/instrument number
                let sampleStr = module.cellFormatted(pattern: patIdx, row: row, channel: ch, field: .instrument)
                    .trimmingCharacters(in: .whitespaces)
                let sampleEmpty = sampleStr.isEmpty || sampleStr == ".."
                let sampleColor = sampleEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellSample)
                NSAttributedString(
                    string: sampleEmpty ? "--" : sampleStr,
                    attributes: [.font: font, .foregroundColor: sampleColor]
                ).draw(at: NSPoint(x: cellX + noteWidth + gap, y: textY))

                // Effect + parameter
                let effectStr = module.cellFormatted(pattern: patIdx, row: row, channel: ch, field: .effect)
                    .trimmingCharacters(in: .whitespaces)
                let paramStr = module.cellFormatted(pattern: patIdx, row: row, channel: ch, field: .parameter)
                    .trimmingCharacters(in: .whitespaces)
                let effectEmpty = effectStr.isEmpty || effectStr == "."
                let effectDisplay = effectEmpty ? "---" : "\(effectStr)\(paramStr)"
                let effectColor = effectEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellEffect)
                NSAttributedString(
                    string: effectDisplay,
                    attributes: [.font: font, .foregroundColor: effectColor]
                ).draw(at: NSPoint(x: cellX + noteWidth + gap + sampleWidth + gap, y: textY))
            }
        }

        // Playhead line at top of current row highlight
        let playheadY = CGFloat(rowsAbove) * rowHeight
        ctx.setFillColor(NSColor(SemanticColors.accent).withAlphaComponent(0.5).cgColor)
        ctx.fill(CGRect(x: 0, y: playheadY, width: bounds.width, height: 1))
    }
}
