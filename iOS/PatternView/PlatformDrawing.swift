import UIKit

typealias PlatformColor = UIColor
typealias PlatformFont = UIFont

extension PlatformFont {
    /// For the tracker grid.
    static func patternCell(size: CGFloat) -> UIFont {
        .monospacedSystemFont(ofSize: size, weight: .medium)
    }
}

/// The user's display settings that our own drawing has to follow.
enum DisplayAccessibility {
    static var reducesMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    static var increasesContrast: Bool { UIAccessibility.isDarkerSystemColorsEnabled }
}
