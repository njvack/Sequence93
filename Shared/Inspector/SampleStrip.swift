import AppKit
import OpenMPTKit
import QuartzCore
import SwiftUI

/// A picture of a sample, with a line in the channel's color wherever a
/// channel is playing it.
struct SampleStrip: NSViewRepresentable {
    static let height: CGFloat = 28

    /// 1-based.
    let sample: Int
    let picture: SamplePicture
    /// Whether to follow playback. Strips that aren't sounding don't redraw.
    let isActive: Bool
    let session: PlayerSession

    func makeNSView(context: Context) -> SampleStripNSView {
        SampleStripNSView(sample: sample, picture: picture, session: session)
    }

    func updateNSView(_ nsView: SampleStripNSView, context: Context) {
        nsView.update(sample: sample, picture: picture, isActive: isActive)
    }

    static func dismantleNSView(_ nsView: SampleStripNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

final class SampleStripNSView: NSView {
    private static let backgroundColor = NSColor(SemanticColors.bg).cgColor
    private static let pictureColor = NSColor(SemanticColors.vizSpectrogram.opacity(0.8)).cgColor
    private static let loopColor = NSColor(SemanticColors.vizSpectrogram.opacity(0.35)).cgColor
    private static let channelColors = SemanticColors.channelColors.map { NSColor($0).cgColor }
    private static let cornerRadius: CGFloat = 3
    private static let lineWidth: CGFloat = 2
    private static let loopBarHeight: CGFloat = 2

    private let session: PlayerSession
    private var sample: Int
    private var picture: SamplePicture
    private var image: CGImage?
    private var isActive = false
    private var frameLink: CADisplayLink?

    init(sample: Int, picture: SamplePicture, session: PlayerSession) {
        self.sample = sample
        self.picture = picture
        self.session = session
        image = Self.image(of: picture)
        super.init(frame: .zero)
        clipsToBounds = true
        // The row's name says what this shows.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(sample: Int, picture: SamplePicture, isActive: Bool) {
        self.sample = sample
        if picture != self.picture {
            self.picture = picture
            image = Self.image(of: picture)
        }
        self.isActive = isActive
        updateFrameLink()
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

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return
        }
        let shape = CGPath(
            roundedRect: bounds,
            cornerWidth: min(Self.cornerRadius, bounds.width / 2),
            cornerHeight: min(Self.cornerRadius, bounds.height / 2),
            transform: nil
        )
        ctx.addPath(shape)
        ctx.clip()
        ctx.setFillColor(Self.backgroundColor)
        ctx.fill(bounds)

        let markers = isActive ? currentMarkers() : []
        for marker in markers {
            if case .region(let range) = marker.place {
                fill(range, color: color(of: marker, opacity: marker.opacity * 0.7), in: ctx)
            }
        }
        drawPicture(in: ctx)
        for marker in markers {
            if case .line(let position) = marker.place {
                drawLine(at: position, color: color(of: marker, opacity: marker.opacity), in: ctx)
            }
        }
    }
}

// MARK: - Private

private extension SampleStripNSView {
    /// The spectrogram as a mask, so it's painted in the current fill color.
    static func image(of picture: SamplePicture) -> CGImage? {
        guard case .spectrogram(let spectrogram) = picture.content,
              let provider = CGDataProvider(data: Data(spectrogram.values) as CFData) else {
            return nil
        }
        return CGImage(
            maskWidth: Spectrogram.columns,
            height: Spectrogram.rows,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: Spectrogram.columns,
            provider: provider,
            decode: [1, 0],  // Masks normally paint where the value is 0.
            shouldInterpolate: true
        )
    }

    func updateFrameLink() {
        guard isActive, window != nil else {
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

    /// The pattern view keeps `session.playbackState` current.
    @objc func tick() {
        needsDisplay = true
    }

    func currentMarkers() -> [SampleMarker] {
        guard let voices = session.playbackState?.voices else {
            return []
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return voices.compactMap { voice in
            voice.sample == sample ? SampleMarker(voice: voice, reduceMotion: reduceMotion) : nil
        }
    }

    func color(of marker: SampleMarker, opacity: Double) -> CGColor? {
        Self.channelColors[marker.channel % Self.channelColors.count].copy(alpha: opacity)
    }

    func drawPicture(in ctx: CGContext) {
        switch picture.content {
        case .spectrogram:
            if let image {
                ctx.setFillColor(Self.pictureColor)
                ctx.draw(image, in: bounds)
            }
        case .waveform(let frames):
            let step = bounds.width / CGFloat(frames.count)
            let points = frames.enumerated().map { index, value in
                CGPoint(
                    x: (CGFloat(index) + 0.5) * step,
                    y: bounds.midY + CGFloat(value) * (bounds.height / 2 - 4)
                )
            }
            ctx.setStrokeColor(Self.pictureColor)
            ctx.setLineWidth(1)
            ctx.addLines(between: points)
            ctx.strokePath()
        }
        if let loop = picture.loop {
            ctx.setFillColor(Self.loopColor)
            ctx.fill(rect(for: loop, height: Self.loopBarHeight))
        }
    }

    func fill(_ range: Range<Double>, color: CGColor?, in ctx: CGContext) {
        guard let color else {
            return
        }
        ctx.setFillColor(color)
        ctx.fill(rect(for: range, height: bounds.height))
    }

    /// The dark edge keeps the darker channel colors visible on a bright
    /// spectrogram.
    func drawLine(at position: Double, color: CGColor?, in ctx: CGContext) {
        guard let color else {
            return
        }
        let x = bounds.width * position
        let line = CGRect(x: x - Self.lineWidth / 2, y: 0, width: Self.lineWidth, height: bounds.height)
        ctx.setFillColor(Self.backgroundColor)
        ctx.fill(line.insetBy(dx: -1, dy: 0))
        ctx.setFillColor(color)
        ctx.fill(line)
    }

    func rect(for range: Range<Double>, height: CGFloat) -> CGRect {
        CGRect(
            x: bounds.width * range.lowerBound,
            y: 0,
            width: max(bounds.width * (range.upperBound - range.lowerBound), Self.lineWidth),
            height: height
        )
    }
}
