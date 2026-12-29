import CoreText
import OpenMPTKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Pattern cells typeset for the pattern views, built a pattern at a time
/// the first time one scrolls into view, so drawing a frame never formats
/// text or takes `ModuleInfo`'s lock.
///
/// Holds one font size; `reset(fontSize:)` drops everything when the lane
/// height changes it.
final class TimelineCellCache {
    /// A typeset string and its width, for centering.
    struct Text {
        let line: CTLine
        let width: CGFloat

        /// Draws in a flipped view, with the baseline at `point`.
        func draw(at point: CGPoint, in ctx: CGContext) {
            // CoreText draws upright with a flipped text matrix.
            ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            ctx.textPosition = point
            CTLineDraw(line, ctx)
        }
    }

    /// One cell. `nil` fields are empty in the pattern.
    struct Cell {
        let note: Text?
        let instrument: Text?
        let effect: Text?
    }

    private let info: ModuleInfo
    private var patterns: [Int: [Cell]] = [:]
    private(set) var fontSize: CGFloat = 0
    private var font: PlatformFont

    /// Dim placeholders for empty fields, in the stacked layout.
    private(set) var emptyNote: Text
    private(set) var emptyInstrument: Text
    private(set) var emptyEffect: Text

    /// - Parameter font: For cells typeset without a `reset(fontSize:)`.
    init(info: ModuleInfo, font: PlatformFont = TimelineCellCache.monospacedFont(size: 12)) {
        self.info = info
        self.font = font
        let placeholder = Self.text("", font: Self.monospacedFont(size: 12), color: .clear)
        emptyNote = placeholder
        emptyInstrument = placeholder
        emptyEffect = placeholder
    }

    /// Advance of one monospaced character per point of font size.
    static let advancePerPoint: CGFloat = {
        let font = monospacedFont(size: 100)
        return ("0" as NSString).size(withAttributes: [.font: font]).width / 100
    }()

    static func monospacedFont(size: CGFloat) -> PlatformFont {
        PlatformFont.monospacedSystemFont(ofSize: size, weight: .medium)
    }

    static func text(_ string: String, font: PlatformFont, color: PlatformColor) -> Text {
        let attributed = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        return Text(line: line, width: width)
    }

    func reset(fontSize: CGFloat) {
        guard fontSize != self.fontSize else {
            return
        }
        self.fontSize = fontSize
        font = Self.monospacedFont(size: fontSize)
        patterns = [:]
        let empty = SemanticColors.cellEmpty.drawingColor.withAlphaComponent(0.5)
        emptyNote = Self.text("···", font: font, color: empty)
        emptyInstrument = Self.text("··", font: font, color: empty)
        emptyEffect = Self.text("···", font: font, color: empty)
    }

    func cell(pattern: Int, row: Int, channel: Int) -> Cell? {
        let channels = info.numChannels
        guard channel >= 0, channel < channels, row >= 0 else {
            return nil
        }
        let cells = cells(forPattern: pattern)
        let index = row * channels + channel
        return index < cells.count ? cells[index] : nil
    }

    // MARK: - Private

    private func cells(forPattern pattern: Int) -> [Cell] {
        if let cached = patterns[pattern] {
            return cached
        }
        let noteColor = SemanticColors.cellNote.drawingColor
        let instrumentColor = SemanticColors.cellSample.drawingColor
        let effectColor = SemanticColors.cellEffect.drawingColor
        let rowCount = max(info.rowsInPattern(pattern), 0)
        var cells: [Cell] = []
        cells.reserveCapacity(rowCount * info.numChannels)
        for row in 0..<rowCount {
            for channel in 0..<info.numChannels {
                let field = { (field: Module.CellField) in
                    self.info.cellFormatted(pattern: pattern, row: row, channel: channel, field: field)
                        .trimmingCharacters(in: .whitespaces)
                }
                let note = field(.note)
                let instrument = field(.instrument)
                let effect = field(.effect)
                let parameter = field(.parameter)
                let hasNote = !note.isEmpty && note != "..."
                let hasInstrument = !instrument.isEmpty && instrument != ".."
                let hasEffect = !effect.isEmpty && effect != "."
                cells.append(Cell(
                    note: hasNote ? Self.text(note, font: font, color: noteColor) : nil,
                    instrument: hasInstrument ? Self.text(instrument, font: font, color: instrumentColor) : nil,
                    effect: hasEffect ? Self.text(effect + parameter, font: font, color: effectColor) : nil
                ))
            }
        }
        patterns[pattern] = cells
        return cells
    }
}
