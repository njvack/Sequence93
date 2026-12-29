import AppKit
import SwiftUI

typealias PlatformColor = NSColor
typealias PlatformFont = NSFont

extension PlatformFont {
    /// For the names in the song inspector.
    static let sampleNameSize: CGFloat = 10

    /// For the tracker grid.
    static func patternCell(size: CGFloat) -> NSFont {
        NSFont(name: "SF Mono", size: size) ?? .monospacedDigitSystemFont(ofSize: size, weight: .medium)
    }
}

extension Color {
    /// For drawing with Core Graphics. In plain sRGB, because SwiftUI's colors
    /// convert to extended sRGB, which makes drawing text several times slower.
    var drawingColor: PlatformColor {
        let color = NSColor(self)
        return color.usingColorSpace(.sRGB) ?? color
    }
}

/// The user's display settings that our own drawing has to follow.
enum DisplayAccessibility {
    static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var increasesContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
}
