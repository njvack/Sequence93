import CoreGraphics

/// Something drawn with Core Graphics that keeps state between frames. Each
/// platform has its own `CanvasView` to put it on screen and run its frames.
protocol CanvasDrawing: AnyObject {
    /// Whether to draw every display frame, or only after an update.
    var isAnimating: Bool { get }
    /// Whether it covers all of its bounds.
    var isOpaque: Bool { get }
    var isScrollable: Bool { get }
    /// Nil hides it from assistive technologies.
    var accessibility: CanvasAccessibility? { get }

    /// Called once per display frame, before drawing, while animating.
    func prepareFrame()
    /// Moves the content up by `distance` points. Only called if it's scrollable.
    func scroll(by distance: CGFloat)
    /// Draws with the origin at the top left and y going down.
    func draw(in ctx: CGContext, bounds: CGRect)
}

struct CanvasAccessibility: Equatable {
    let label: String
    let value: String
}
