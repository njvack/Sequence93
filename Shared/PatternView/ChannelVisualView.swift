import OpenMPTKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One channel's scope and level meter, for the headers above the tracker
/// grid. The timeline draws its own.
struct ChannelVisualView: View {
    static let height: CGFloat = 24

    /// 0-based.
    let channel: Int
    /// By 1-based sample number.
    let waveforms: [Int: [Float]]
    let showsScope: Bool
    let showsMeter: Bool
    let session: PlayerSession

    var body: some View {
        CanvasView {
            ChannelVisualDrawing(channel: channel, session: session)
        } update: { drawing in
            drawing.update(waveforms: waveforms, showsScope: showsScope, showsMeter: showsMeter, isActive: session.isPlaying)
        }
    }
}

final class ChannelVisualDrawing: CanvasDrawing {
    private static let meterTrackColor = SemanticColors.divider.drawingColor.cgColor
    private static let meterLevelColor = SemanticColors.accent.drawingColor.cgColor
    private static let meterWidth: CGFloat = 5
    private static let meterGap: CGFloat = 6

    private let channel: Int
    private let session: PlayerSession
    private let scopeColor: CGColor
    private var waveforms: [Int: [Float]] = [:]
    private var showsScope = false
    private var showsMeter = false
    private var isActive = false

    init(channel: Int, session: PlayerSession) {
        self.channel = channel
        self.session = session
        scopeColor = SemanticColors.channel(channel).drawingColor.cgColor
    }

    func update(waveforms: [Int: [Float]], showsScope: Bool, showsMeter: Bool, isActive: Bool) {
        self.waveforms = waveforms
        self.showsScope = showsScope
        self.showsMeter = showsMeter
        self.isActive = isActive
    }

    var isAnimating: Bool { isActive }
    var isOpaque: Bool { false }
    var isScrollable: Bool { false }
    var accessibility: CanvasAccessibility? { nil }

    /// The pattern grid keeps `session.playbackState` current.
    func prepareFrame() -> Bool { true }
    func scroll(by distance: CGFloat) {}

    func draw(in ctx: CGContext, bounds: CGRect) {
        let state = isActive ? session.playbackState : nil
        if showsScope {
            var scope = bounds
            if showsMeter {
                scope.size.width = max(scope.width - Self.meterWidth - Self.meterGap, 0)
            }
            let trace = ScopeTrace(
                channel: channel, voices: state?.voices ?? [], waveforms: waveforms, pointCount: Int(scope.width)
            )
            ctx.setStrokeColor(scopeColor)
            ctx.setLineWidth(1)
            ctx.addLines(between: trace.points(in: scope))
            ctx.strokePath()
        }
        if showsMeter {
            let track = CGRect(x: bounds.maxX - Self.meterWidth, y: 0, width: Self.meterWidth, height: bounds.height)
            let level = state.map { $0.level(ofChannel: channel) } ?? 0
            ctx.setFillColor(Self.meterTrackColor)
            ctx.fill(track)
            ctx.setFillColor(Self.meterLevelColor)
            ctx.fill(CGRect(x: track.minX, y: track.maxY - track.height * level, width: track.width, height: track.height * level))
        }
    }
}
