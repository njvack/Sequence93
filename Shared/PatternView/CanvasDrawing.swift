import CoreGraphics

/// Something drawn with Core Graphics that keeps state between frames. Each
/// platform has its own `CanvasView` to put it on screen and run its frames.
protocol CanvasDrawing: AnyObject {
    /// Whether to call `prepareFrame()` every display frame, or only draw after
    /// an update.
    var isAnimating: Bool { get }
    /// Whether it covers all of its bounds.
    var isOpaque: Bool { get }
    var isScrollable: Bool { get }
    /// Nil hides it from assistive technologies.
    var accessibility: CanvasAccessibility? { get }

    /// Called once per display frame while animating. Returns whether to draw:
    /// false if it would look the same as last time.
    func prepareFrame() -> Bool
    /// Moves the content up by `distance` points. Only called if it's scrollable.
    func scroll(by distance: CGFloat)
    /// Draws with the origin at the top left and y going down.
    func draw(in ctx: CGContext, bounds: CGRect)
}

struct CanvasAccessibility: Equatable {
    let label: String
    let value: String
}
