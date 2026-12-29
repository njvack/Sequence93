import SwiftUI

// ─────────────────────────────────────────────────────────────
// Sequence93 — Semantic Color Tokens
// Maps Palette entries to named UI roles.
// Source of truth: Sequence93 Design System / colors_and_type.css
// ─────────────────────────────────────────────────────────────

enum SemanticColors {

    // MARK: — Surfaces
    static let bg:           Color = Palette.ink        // #111012 — window background
    static let surface:      Color = Palette.charcoal   // #1f1e1f — panel / sidebar base
    static let surfaceRaised:Color = Palette.graphite   // #323033 — popover, raised card

    // MARK: — Borders & Dividers
    static let border:       Color = Palette.slate      // #5b565e
    static let divider:      Color = Palette.graphite   // #323033

    // MARK: — Text
    static let textPrimary:  Color = Palette.mist       // #e6e2e6 — softer than pure white, reduces halation
    static let textSecondary:Color = Palette.silver     // #989498
    static let textTertiary: Color = Palette.steel      // #666166
    static let textDisabled: Color = Palette.slate      // #5b565e

    // MARK: — Interactive (warm greens — distinct from cool data-vis palette)
    static let accent:       Color = Palette.lime       // #7cad15 — buttons, active controls
    static let accentDim:    Color = Palette.moss       // #4c6b0d — hover, secondary interactive
    static let selectionBg:  Color = Palette.lime.opacity(0.18)

    // MARK: — Status
    static let warning:      Color = Palette.gold       // #f9ca54
    static let destructive:  Color = Palette.tomato     // #f35039
    static let success:      Color = Palette.green      // #57b549 — true green, distinct from lime accent

    // MARK: — Pattern View Cells
    static let cellNote:     Color = Palette.skyBlue    // #55a5f6
    static let cellSample:   Color = Palette.chartreuse  // #dcf41f
    static let cellEffect:   Color = Palette.purple     // #9386c7
    static let cellEmpty:    Color = Palette.steel      // #666166 — dimmed empty cells
    static let patternShade: Color = Palette.white.opacity(0.04) // behind every other pattern in the tracker grid

    // MARK: — Channel Colors
    // 8-entry set cycling through the cool palette; use channel(_:) for indexed access.
    static let channelColors: [Color] = [
        Palette.skyBlue,      // 0
        Palette.cyan,         // 1
        Palette.teal,         // 2
        Palette.periwinkle,   // 3
        Palette.blue,         // 4
        Palette.purple,       // 5
        Palette.violet,       // 6
        Palette.navy,         // 7
    ]

    static func channel(_ index: Int) -> Color {
        channelColors[index % channelColors.count]
    }

    // MARK: — Visualization
    // Per-channel scopes and radial view use channel(_:) above.
    static let vizStereo:    Color = Palette.mist       // #e6e2e6 — stereo mix oscilloscope
    static let vizSpectrogram: Color = Palette.white    // opacity applied at draw site
    static let vizWaveform:  Color = Palette.darkTeal   // #415e55 — muted waveform in sample inspector
}
