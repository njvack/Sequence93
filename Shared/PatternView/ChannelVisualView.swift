import AppKit
import OpenMPTKit
import QuartzCore
import SwiftUI

/// One channel's scope and level meter, for the headers above the tracker
/// grid. The timeline draws its own.
struct ChannelVisualView: NSViewRepresentable {
    static let height: CGFloat = 24

    /// 0-based.
    let channel: Int
    /// By 1-based sample number.
    let waveforms: [Int: [Float]]
    let showsScope: Bool
    let showsMeter: Bool
    let session: PlayerSession

    func makeNSView(context: Context) -> ChannelVisualNSView {
        ChannelVisualNSView(channel: channel, session: session)
    }

    func updateNSView(_ nsView: ChannelVisualNSView, context: Context) {
        nsView.update(waveforms: waveforms, showsScope: showsScope, showsMeter: showsMeter, isActive: session.isPlaying)
    }

    static func dismantleNSView(_ nsView: ChannelVisualNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

final class ChannelVisualNSView: NSView {
    private static let meterTrackColor = NSColor(SemanticColors.divider).cgColor
    private static let meterLevelColor = NSColor(SemanticColors.accent).cgColor
    private static let meterWidth: CGFloat = 5
    private static let meterGap: CGFloat = 6

    private let channel: Int
    private let session: PlayerSession
    private let scopeColor: CGColor
    private var waveforms: [Int: [Float]] = [:]
    private var showsScope = false
    private var showsMeter = false
    private var isActive = false
    private var frameLink: CADisplayLink?

    init(channel: Int, session: PlayerSession) {
        self.channel = channel
        self.session = session
        scopeColor = NSColor(SemanticColors.channel(channel)).cgColor
        super.init(frame: .zero)
        clipsToBounds = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(waveforms: [Int: [Float]], showsScope: Bool, showsMeter: Bool, isActive: Bool) {
        self.waveforms = waveforms
        self.showsScope = showsScope
        self.showsMeter = showsMeter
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

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return
        }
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

// MARK: - Private

private extension ChannelVisualNSView {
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

    /// The pattern grid keeps `session.playbackState` current.
    @objc func tick() {
        needsDisplay = true
    }
}
