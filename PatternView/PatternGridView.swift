import AppKit
import SwiftUI
import SwiftModCore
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
        guard patIdx < module.patterns.count else { return }
        let pattern = module.patterns[patIdx]
        let currentRow = player.rowIndex

        let rowHeight = Self.rowHeight
        let rowsAbove = Self.rowsAbove
        let totalRows = Int(ceil(bounds.height / rowHeight)) + 1
        let channelCount = module.channelCount

        let charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
        let noteWidth = 3 * charWidth
        let sampleWidth = 2 * charWidth
        let effectWidth = 3 * charWidth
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

            // Row number
            if row >= 0, row < pattern.rowCount {
                let rowNumStr = String(format: "%02X", row)
                let rowNumColor = row == currentRow
                    ? NSColor(SemanticColors.accent)
                    : NSColor(SemanticColors.textTertiary)
                let rowNumAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: rowNumColor]
                NSAttributedString(string: rowNumStr, attributes: rowNumAttrs)
                    .draw(at: NSPoint(x: 4, y: textY))
            }

            guard row >= 0, row < pattern.rowCount else { continue }
            let notes = pattern.rows[row]

            for (ch, note) in notes.enumerated() {
                let cellX = Self.rowNumWidth + CGFloat(ch) * channelWidth + Self.cellPadding

                // Channel separator
                if ch > 0 {
                    ctx.setFillColor(NSColor(SemanticColors.divider).cgColor)
                    ctx.fill(CGRect(
                        x: Self.rowNumWidth + CGFloat(ch) * channelWidth,
                        y: y,
                        width: 0.5,
                        height: rowHeight
                    ))
                }

                // Note
                let noteStr = noteString(note.noteValue)
                let noteEmpty = note.noteValue == nil
                let noteColor = noteEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellNote)
                NSAttributedString(
                    string: noteStr,
                    attributes: [.font: font, .foregroundColor: noteColor]
                ).draw(at: NSPoint(x: cellX, y: textY))

                // Sample
                let sampleStr = note.instrument.map { String(format: "%02X", $0) } ?? "--"
                let sampleEmpty = note.instrument == nil
                let sampleColor = sampleEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellSample)
                NSAttributedString(
                    string: sampleStr,
                    attributes: [.font: font, .foregroundColor: sampleColor]
                ).draw(at: NSPoint(x: cellX + noteWidth + gap, y: textY))

                // Effect
                let effectStr: String
                let effectEmpty: Bool
                if let raw = note.rawEffect, let param = note.rawEffectParam, (raw != 0 || param != 0) {
                    effectStr = String(format: "%X%02X", raw, param)
                    effectEmpty = false
                } else {
                    effectStr = "---"
                    effectEmpty = true
                }
                let effectColor = effectEmpty ? NSColor(SemanticColors.cellEmpty) : NSColor(SemanticColors.cellEffect)
                NSAttributedString(
                    string: effectStr,
                    attributes: [.font: font, .foregroundColor: effectColor]
                ).draw(at: NSPoint(x: cellX + noteWidth + gap + sampleWidth + gap, y: textY))
            }
        }

        // Playhead line (top edge of current row highlight)
        let playheadY = CGFloat(rowsAbove) * rowHeight
        ctx.setFillColor(NSColor(SemanticColors.accent).withAlphaComponent(0.5).cgColor)
        ctx.fill(CGRect(x: 0, y: playheadY, width: bounds.width, height: 1))
    }

    private let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    private func noteString(_ nv: NoteValue?) -> String {
        switch nv {
        case .none:          return "---"
        case .noteOff:       return "OFF"
        case .noteCut:       return "CUT"
        case .noteFade:      return "FAD"
        case .note(let n):
            let name = noteNames[n % 12]
            let octave = n / 12
            return name.count == 1 ? "\(name)-\(octave)" : "\(name)\(octave)"
        }
    }
}
