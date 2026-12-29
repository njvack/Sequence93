import QuartzCore
import SwiftUI
import UIKit

/// Shows a `CanvasDrawing`, which lives as long as the view does.
struct CanvasView<Drawing: CanvasDrawing>: UIViewRepresentable {
    let make: () -> Drawing
    let update: (Drawing) -> Void

    init(make: @escaping () -> Drawing, update: @escaping (Drawing) -> Void) {
        self.make = make
        self.update = update
    }

    func makeCoordinator() -> Drawing {
        make()
    }

    func makeUIView(context: Context) -> CanvasUIView {
        CanvasUIView(drawing: context.coordinator)
    }

    func updateUIView(_ uiView: CanvasUIView, context: Context) {
        update(context.coordinator)
        uiView.drawingDidChange()
    }

    static func dismantleUIView(_ uiView: CanvasUIView, coordinator: Drawing) {
        uiView.tearDown()
    }
}

final class CanvasUIView: UIView {
    private let drawing: any CanvasDrawing
    private var frameLink: CADisplayLink?
    private var shownAccessibility: CanvasAccessibility?

    init(drawing: any CanvasDrawing) {
        self.drawing = drawing
        super.init(frame: .zero)
        clipsToBounds = true
        isOpaque = drawing.isOpaque
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = drawing.accessibility != nil
        accessibilityTraits = .updatesFrequently
        if drawing.isScrollable {
            addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan)))
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func drawingDidChange() {
        updateFrameLink()
        updateAccessibility()
        setNeedsDisplay()
    }

    func tearDown() {
        frameLink?.invalidate()
        frameLink = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        tearDown()
        updateFrameLink()
    }

    override func draw(_ rect: CGRect) {
        if let ctx = UIGraphicsGetCurrentContext() {
            drawing.draw(in: ctx, bounds: bounds)
        }
    }
}

// MARK: - Private

private extension CanvasUIView {
    func updateFrameLink() {
        guard drawing.isAnimating, window != nil else {
            tearDown()
            return
        }
        guard frameLink == nil else {
            return
        }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        frameLink = link
    }

    @objc func tick() {
        let needsDrawing = drawing.prepareFrame()
        updateAccessibility()
        if needsDrawing {
            setNeedsDisplay()
        }
    }

    @objc func pan(_ recognizer: UIPanGestureRecognizer) {
        drawing.scroll(by: -recognizer.translation(in: self).y)
        recognizer.setTranslation(.zero, in: self)
        setNeedsDisplay()
    }

    func updateAccessibility() {
        guard let accessibility = drawing.accessibility, accessibility != shownAccessibility else {
            return
        }
        shownAccessibility = accessibility
        accessibilityLabel = accessibility.label
        accessibilityValue = accessibility.value
    }
}
