import AppKit
import QuickLookUI
import SwiftUI

/// What Finder shows for a module when you press Space, and in its preview
/// pane. Each preview gets its own controller and its own player.
final class PreviewViewController: NSViewController {
    private static let size = CGSize(width: 960, height: 600)

    private let session = PlayerSession()

    override func loadView() {
        view = NSView(frame: CGRect(origin: .zero, size: Self.size))
        preferredContentSize = Self.size
        // The palette in Design/ is dark only. SwiftUI's preferredColorScheme
        // does nothing here, because the window belongs to Finder.
        view.appearance = NSAppearance(named: .darkAqua)
    }

    // The preview can stay in memory after it's closed, so it has to be told
    // to be quiet.
    override func viewWillDisappear() {
        super.viewWillDisappear()
        session.pause()
    }
}

// MARK: - QLPreviewingController

extension PreviewViewController: QLPreviewingController {
    /// Doesn't start playing: Finder's preview pane asks for a preview of
    /// every file you select, and there's no telling it apart from Space.
    func preparePreviewOfFile(at url: URL) async throws {
        try session.load(Data(contentsOf: url))
        session.stereoSeparation = StereoSeparation.standard
        session.delegate = self
        show(SongPreview(session: session, fileName: url.lastPathComponent))
    }
}

// MARK: - PlayerSessionDelegate

extension PreviewViewController: PlayerSessionDelegate {
    func playerSessionDidFinishSong(_ session: PlayerSession) {
        session.stop()
    }

    func playerSessionDidSeek(_ session: PlayerSession, toSeconds seconds: Double) {}
}

// MARK: - Private

private extension PreviewViewController {
    func show(_ preview: SongPreview) {
        let hostingView = NSHostingView(rootView: preview)
        // Finder decides the size.
        hostingView.sizingOptions = []
        hostingView.frame = view.bounds
        hostingView.autoresizingMask = [.width, .height]
        view.addSubview(hostingView)
    }
}
