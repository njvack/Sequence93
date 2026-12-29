import AppKit
import QuartzCore
import SwiftUI

/// Shows a `CanvasDrawing`, which lives as long as the view does.
struct CanvasView<Drawing: CanvasDrawing>: NSViewRepresentable {
    let make: () -> Drawing
    let update: (Drawing) -> Void

    init(make: @escaping () -> Drawing, update: @escaping (Drawing) -> Void) {
        self.make = make
        self.update = update
    }

    func makeCoordinator() -> Drawing {
        make()
    }

    func makeNSView(context: Context) -> CanvasNSView {
        CanvasNSView(drawing: context.coordinator)
    }

    func updateNSView(_ nsView: CanvasNSView, context: Context) {
        update(context.coordinator)
        nsView.drawingDidChange()
    }

    static func dismantleNSView(_ nsView: CanvasNSView, coordinator: Drawing) {
        nsView.tearDown()
    }
}

final class CanvasNSView: NSView {
    private let drawing: any CanvasDrawing
    private var frameLink: CADisplayLink?
    private var shownAccessibility: CanvasAccessibility?

    init(drawing: any CanvasDrawing) {
        self.drawing = drawing
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(drawing.accessibility != nil)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func drawingDidChange() {
        updateFrameLink()
        updateAccessibility()
        needsDisplay = true
    }

    func tearDown() {
        frameLink?.invalidate()
        frameLink = nil
    }

    // A view's display link follows whichever screen the window is on.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        tearDown()
        updateFrameLink()
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { drawing.isOpaque }

    override func scrollWheel(with event: NSEvent) {
        guard drawing.isScrollable else {
            super.scrollWheel(with: event)
            return
        }
        drawing.scroll(by: -event.scrollingDeltaY)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if let ctx = NSGraphicsContext.current?.cgContext {
            drawing.draw(in: ctx, bounds: bounds)
        }
    }
}

// MARK: - Private

private extension CanvasNSView {
    func updateFrameLink() {
        guard drawing.isAnimating, window != nil else {
            tearDown()
            return
        }
        guard frameLink == nil else {
            return
        }
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        frameLink = link
    }

    @objc func tick() {
        let needsDrawing = drawing.prepareFrame()
        updateAccessibility()
        if needsDrawing {
            needsDisplay = true
        }
    }

    func updateAccessibility() {
        guard let accessibility = drawing.accessibility, accessibility != shownAccessibility else {
            return
        }
        shownAccessibility = accessibility
        setAccessibilityLabel(accessibility.label)
        setAccessibilityValue(accessibility.value)
    }
}
