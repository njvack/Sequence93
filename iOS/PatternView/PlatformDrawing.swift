import SwiftUI
import UIKit

typealias PlatformColor = UIColor
typealias PlatformFont = UIFont

extension PlatformFont {
    /// For the names in the song inspector.
    static let sampleNameSize: CGFloat = 12

    /// For the tracker grid.
    static func patternCell(size: CGFloat) -> UIFont {
        .monospacedSystemFont(ofSize: size, weight: .medium)
    }
}

extension Color {
    /// For drawing with Core Graphics. In plain sRGB, because SwiftUI's colors
    /// convert to extended sRGB, which makes drawing text several times slower.
    var drawingColor: PlatformColor {
        let color = UIColor(self)
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
              let converted = color.cgColor.converted(to: sRGB, intent: .defaultIntent, options: nil) else {
            return color
        }
        return UIColor(cgColor: converted)
    }
}

/// The user's display settings that our own drawing has to follow.
enum DisplayAccessibility {
    static var reducesMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    static var increasesContrast: Bool { UIAccessibility.isDarkerSystemColorsEnabled }
}
