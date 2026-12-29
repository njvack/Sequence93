import OpenMPTKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A picture of a sample, with a line in the channel's color wherever a
/// channel is playing it.
struct SampleStrip: View {
    static let height: CGFloat = 28

    /// 1-based.
    let sample: Int
    let picture: SamplePicture
    /// Whether to follow playback. Strips that aren't sounding don't redraw.
    let isActive: Bool
    let session: PlayerSession

    var body: some View {
        CanvasView {
            SampleStripDrawing(sample: sample, picture: picture, session: session)
        } update: { drawing in
            drawing.update(sample: sample, picture: picture, isActive: isActive)
        }
    }
}

final class SampleStripDrawing: CanvasDrawing {
    private static let backgroundColor = SemanticColors.bg.drawingColor.cgColor
    private static let pictureColor = SemanticColors.vizSpectrogram.opacity(0.8).drawingColor.cgColor
    private static let loopColor = SemanticColors.vizSpectrogram.opacity(0.35).drawingColor.cgColor
    private static let channelColors = SemanticColors.channelColors.map { $0.drawingColor.cgColor }
    private static let cornerRadius: CGFloat = 3
    private static let lineWidth: CGFloat = 2
    private static let loopBarHeight: CGFloat = 2

    private let session: PlayerSession
    private var sample: Int
    private var picture: SamplePicture
    private var image: CGImage?
    private var isActive = false

    init(sample: Int, picture: SamplePicture, session: PlayerSession) {
        self.sample = sample
        self.picture = picture
        self.session = session
        image = Self.image(of: picture)
    }

    func update(sample: Int, picture: SamplePicture, isActive: Bool) {
        self.sample = sample
        if picture != self.picture {
            self.picture = picture
            image = Self.image(of: picture)
        }
        self.isActive = isActive
    }

    var isAnimating: Bool { isActive }
    var isOpaque: Bool { false }
    var isScrollable: Bool { false }
    /// The row's name says what this shows.
    var accessibility: CanvasAccessibility? { nil }

    /// The pattern view keeps `session.playbackState` current.
    func prepareFrame() -> Bool { true }
    func scroll(by distance: CGFloat) {}

    func draw(in ctx: CGContext, bounds: CGRect) {
        // Images and waveforms have y going up.
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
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
                fill(range, color: color(of: marker, opacity: marker.opacity * 0.7), in: ctx, bounds: bounds)
            }
        }
        drawPicture(in: ctx, bounds: bounds)
        for marker in markers {
            if case .line(let position) = marker.place {
                drawLine(at: position, color: color(of: marker, opacity: marker.opacity), in: ctx, bounds: bounds)
            }
        }
    }
}

// MARK: - Private

private extension SampleStripDrawing {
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

    func currentMarkers() -> [SampleMarker] {
        guard let voices = session.playbackState?.voices else {
            return []
        }
        let reduceMotion = DisplayAccessibility.reducesMotion
        return voices.compactMap { voice in
            voice.sample == sample ? SampleMarker(voice: voice, reduceMotion: reduceMotion) : nil
        }
    }

    func color(of marker: SampleMarker, opacity: Double) -> CGColor? {
        Self.channelColors[marker.channel % Self.channelColors.count].copy(alpha: opacity)
    }

    func drawPicture(in ctx: CGContext, bounds: CGRect) {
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
            ctx.fill(rect(for: loop, height: Self.loopBarHeight, in: bounds))
        }
    }

    func fill(_ range: Range<Double>, color: CGColor?, in ctx: CGContext, bounds: CGRect) {
        guard let color else {
            return
        }
        ctx.setFillColor(color)
        ctx.fill(rect(for: range, height: bounds.height, in: bounds))
    }

    /// The dark edge keeps the darker channel colors visible on a bright
    /// spectrogram.
    func drawLine(at position: Double, color: CGColor?, in ctx: CGContext, bounds: CGRect) {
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

    func rect(for range: Range<Double>, height: CGFloat, in bounds: CGRect) -> CGRect {
        CGRect(
            x: bounds.width * range.lowerBound,
            y: 0,
            width: max(bounds.width * (range.upperBound - range.lowerBound), Self.lineWidth),
            height: height
        )
    }
}
