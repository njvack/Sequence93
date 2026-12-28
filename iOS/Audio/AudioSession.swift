import AVFoundation
import OSLog

/// The app's share of the device's audio: plays on in the background, and makes
/// way for phone calls, other apps and unplugged headphones.
final class AudioSession {
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "audio")
    private let session = AVAudioSession.sharedInstance()
    private weak var player: QueuePlayer?
    /// Whether an interruption stopped the music, rather than the user.
    private var wasInterrupted = false

    /// Call once. Until something plays, other apps' audio is left alone.
    func start(for player: QueuePlayer) {
        self.player = player
        do {
            try session.setCategory(.ambient)
        } catch {
            Self.logger.error("Couldn't set the audio category: \(error)")
        }
        // These observers stay as long as the app does.
        let center = NotificationCenter.default
        _ = center.addObserver(forName: AVAudioSession.didBecomeInactiveNotification, object: nil, queue: .main) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
            guard context?.source == .system else {
                return
            }
            MainActor.assumeIsolated {
                self?.interrupt()
            }
        }
        _ = center.addObserver(forName: AVAudioSession.resumptionRecommendationNotification, object: nil, queue: .main) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
            let shouldResume = context?.recommendation == .shouldResume
            MainActor.assumeIsolated {
                self?.endInterruption(shouldResume: shouldResume)
            }
        }
        _ = center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let reason = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                .flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated {
                self?.handleRouteChange(reason)
            }
        }
    }

    /// Takes over from other apps' audio.
    func prepareToPlay() throws {
        wasInterrupted = false
        if session.category != .playback {
            try session.setCategory(.playback)
        }
        try session.setActive(true)
    }
}

// MARK: - Private

private extension AudioSession {
    func interrupt() {
        if let player, player.session.isPlaying {
            player.pause()
            wasInterrupted = true
        }
    }

    func endInterruption(shouldResume: Bool) {
        if wasInterrupted, shouldResume {
            player?.play()
        }
        wasInterrupted = false
    }

    /// When headphones go away, the music shouldn't carry on out loud.
    func handleRouteChange(_ reason: AVAudioSession.RouteChangeReason?) {
        if reason == .oldDeviceUnavailable, let player, player.session.isPlaying {
            player.pause()
        }
    }
}
