import SwiftUI

// ─────────────────────────────────────────────────────────────
// Sequence93 — Glass Surface Tokens (macOS 26 / Liquid Glass)
// Source of truth: Sequence93 Design System / colors_and_type.css
//
// NOTE: In a real SwiftUI app, most of these are realized via
// .background(.regularMaterial) / .ultraThinMaterial etc., which
// automatically sample the desktop wallpaper. The constants here
// are for custom layers, tint overlays, and non-material surfaces.
// ─────────────────────────────────────────────────────────────

enum GlassMaterials {

    // MARK: — Window shell
    // The outermost window background. Use as a Color layer beneath .ultraThinMaterial
    // when building a custom NSWindow with custom chrome.
    static let windowBase     = Color(red: 0x0a/0xff, green: 0x09/0xff, blue: 0x0b/0xff).opacity(0.92)
    static let windowRadius:    CGFloat = 24

    // MARK: — Floating panels (sidebar, inspector)
    // Applied behind .regularMaterial or as a standalone tint.
    static let panelBase      = Color(red: 0x16/0xff, green: 0x14/0xff, blue: 0x18/0xff).opacity(0.72)
    static let panelRadius:     CGFloat = 14
    static let panelBorder      = Color.white.opacity(0.09)
    static let panelInsetHighlight = Color.white.opacity(0.06)

    // MARK: — Toolbar strip
    static let toolbarBase    = Color(red: 0x14/0xff, green: 0x12/0xff, blue: 0x16/0xff).opacity(0.80)
    static let toolbarBorder    = Color.white.opacity(0.08)

    // MARK: — Glass pill / HUD (position readout, format tag)
    static let pillBase       = Color.white.opacity(0.07)
    static let pillBorder       = Color.white.opacity(0.12)
    static let pillRadius:      CGFloat = 8

    // MARK: — Accent glass (selection highlight, playhead row)
    static let accentBase     = SemanticColors.accent.opacity(0.12)
    static let accentBorder     = SemanticColors.accent.opacity(0.25)

    // MARK: — Glass button (toolbar controls)
    static let buttonBase     = Color.white.opacity(0.07)
    static let buttonBorder     = Color.white.opacity(0.13)
    static let buttonRadius:    CGFloat = 8

    // MARK: — Active / pressed button
    static let buttonActiveBase   = SemanticColors.accent.opacity(0.18)
    static let buttonActiveBorder = SemanticColors.accent.opacity(0.30)
}

// MARK: — Convenience ViewModifiers

struct GlassPanelModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    GlassMaterials.panelBase
                    Color.white.opacity(0.06) // inset highlight
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: GlassMaterials.panelRadius, style: .continuous)
                    .strokeBorder(GlassMaterials.panelBorder, lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: GlassMaterials.panelRadius, style: .continuous))
    }
}

struct GlassPillModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(GlassMaterials.pillBase)
            .overlay(
                RoundedRectangle(cornerRadius: GlassMaterials.pillRadius, style: .continuous)
                    .strokeBorder(GlassMaterials.pillBorder, lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: GlassMaterials.pillRadius, style: .continuous))
    }
}

struct GlassButtonModifier: ViewModifier {
    var isActive: Bool = false
    func body(content: Content) -> some View {
        content
            .background(isActive ? GlassMaterials.buttonActiveBase : GlassMaterials.buttonBase)
            .overlay(
                RoundedRectangle(cornerRadius: GlassMaterials.buttonRadius, style: .continuous)
                    .strokeBorder(
                        isActive ? GlassMaterials.buttonActiveBorder : GlassMaterials.buttonBorder,
                        lineWidth: 0.5
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: GlassMaterials.buttonRadius, style: .continuous))
    }
}

extension View {
    func glassPanel() -> some View {
        modifier(GlassPanelModifier())
    }
    func glassPill() -> some View {
        modifier(GlassPillModifier())
    }
    func glassButton(isActive: Bool = false) -> some View {
        modifier(GlassButtonModifier(isActive: isActive))
    }
}
