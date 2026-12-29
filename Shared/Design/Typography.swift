import SwiftUI

// ─────────────────────────────────────────────────────────────
// Sequence93 — Typography Scale
// Source of truth: Sequence93 Design System / colors_and_type.css
// ─────────────────────────────────────────────────────────────

enum Typography {

    // MARK: — Section header (ORD / PAT / ROW style labels)
    // 9pt · semibold · all-caps · wide tracking
    static let sectionHeader: Font = .system(size: 9, weight: .semibold)
    static let sectionHeaderTracking: CGFloat = 0.08 // em — apply via .tracking()

    // MARK: — Pattern cell / monospace data
    // 12pt · medium · SF Mono
    // Used for: tracker cell notation (C-3 01 1F3), hex values, position HUD
    static let cell: Font = Font.custom("SF Mono", size: 12).weight(.medium)

    // MARK: — Player state tables
    // 11pt · regular · system monospaced. Columns are lined up with spaces,
    // so this can't be a font that might be missing.
    static let stateTable: Font = .system(size: 11, design: .monospaced)

    // MARK: — Body / list item
    // 13pt · regular
    static let body: Font = .system(size: 13, weight: .regular)

    // MARK: — Secondary body
    // 13pt · regular — composer names, metadata, helper text
    static let secondary: Font = .system(size: 13, weight: .regular)

    // MARK: — Toolbar value (BPM, time, length)
    // 12pt · medium — compact numerics in toolbar
    static let toolbarValue: Font = .system(size: 12, weight: .medium)

    // MARK: — Mini label
    // 9pt · semibold — ORD / PAT / ROW, column headers, format tags
    static let mini: Font = .system(size: 9, weight: .semibold)

    // MARK: — Song title
    // 13pt · semibold — title in toolbar (not large display; keeps toolbar compact)
    static let songTitle: Font = .system(size: 13, weight: .semibold)

    // MARK: — Sample name in inspector
    // 10pt (12pt on iOS) · regular · system monospaced
    static let sampleName: Font = .system(size: PlatformFont.sampleNameSize, design: .monospaced)
}

// MARK: — Convenience modifiers

extension View {
    /// Applies section header style: 9pt semibold, all-caps, wide tracking, tertiary color.
    func sectionHeaderStyle() -> some View {
        self
            .font(Typography.sectionHeader)
            .tracking(Typography.sectionHeaderTracking * 9)
            .textCase(.uppercase)
            .foregroundStyle(SemanticColors.textTertiary)
    }

    /// Applies pattern cell style: SF Mono 12pt medium.
    func cellStyle(color: Color = SemanticColors.textPrimary) -> some View {
        self
            .font(Typography.cell)
            .foregroundStyle(color)
    }
}
