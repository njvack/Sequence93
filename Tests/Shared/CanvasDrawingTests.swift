import CoreGraphics
import Foundation
import OpenMPTKit
import SwiftUI
import Testing
@testable import Sequence93

@MainActor
struct CanvasDrawingTests {
    private let session = PlayerSession(defaults: Fixtures.defaults())
    private let info: ModuleInfo

    init() throws {
        try session.load(Fixtures.mod(title: "Still"))
        info = try #require(session.info)
    }

    @Test func trackerGridDrawsOnlyChanges() throws {
        try expectOneDraw(PatternGridDrawing(info: info, subsong: 0, player: session))
    }

    @Test func timelineDrawsOnlyChanges() throws {
        try expectOneDraw(TimelinePatternDrawing(info: info, subsong: 0, player: session, zoom: TimelineLayout.defaultZoom))
    }

    @Test func drawingColorsArePlainSRGB() {
        let color = SemanticColors.accent.opacity(0.5).drawingColor.cgColor
        #expect(color.colorSpace?.name == CGColorSpace.sRGB)
        #expect(abs(color.alpha - 0.5) < 0.001)
    }

    /// The song is stopped, so once it's drawn there's nothing new to draw.
    private func expectOneDraw(_ drawing: some CanvasDrawing) throws {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let context = try #require(CGContext(
            data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        #expect(drawing.prepareFrame())
        drawing.draw(in: context, bounds: bounds)
        #expect(!drawing.prepareFrame())
    }
}
