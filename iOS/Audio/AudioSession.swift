import AVFoundation
import OSLog

/// The app's share of the device's audio: plays on in the background, and makes
/// way for phone calls, other apps and unplugged headphones.
final class AudioSession {
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "audio")
    private weak var player: QueuePlayer?
    /// Whether we have the device's audio, so that songs can play.
    private(set) var isActive = false
    /// Whether an interruption stopped the music, rather than the user.
    private var wasInterrupted = false

    /// Call once. Until something plays, other apps' audio is left alone.
    func start(for player: QueuePlayer) {
        self.player = player
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient)
        } catch {
            Self.logger.error("Couldn't set the audio category: \(error)")
        }
        // These observers stay as long as the app does.
        let center = NotificationCenter.default
        _ = center.addObserver(forName: AVAudioSession.didBecomeInactiveNotification, object: nil, queue: .main) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
            let isInterruption = context?.source == .system
            MainActor.assumeIsolated {
                self?.isActive = false
                if isInterruption {
                    self?.interrupt()
                }
            }
        }
        _ = center.addObserver(forName: AVAudioSession.resumptionRecommendationNotification, object: nil, queue: .main) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
            let shouldResume = context?.recommendation == .shouldResume
            MainActor.assumeIsolated {
                self?.endInterruption(shouldResume: shouldResume)
            }
        }
        _ = center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isActive = false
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
    func activate() async throws {
        wasInterrupted = false
        try await Self.activateForPlayback()
        isActive = true
    }
}

// MARK: - Private

private extension AudioSession {
    /// Off the main actor, because the system can take a while over this.
    @concurrent
    nonisolated static func activateForPlayback() async throws {
        let session = AVAudioSession.sharedInstance()
        if session.category != .playback {
            // Long-form audio shares its AirPlay speaker with Music and Podcasts.
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
        }
        // False is only for a route picker on Apple Watch.
        _ = try await session.activate()
    }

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

    /// AirPlay's delay is much longer than the built-in speaker's. And when
    /// headphones go away, the music shouldn't carry on out loud.
    func handleRouteChange(_ reason: AVAudioSession.RouteChangeReason?) {
        player?.session.updateOutputLatency()
        if reason == .oldDeviceUnavailable, let player, player.session.isPlaying {
            player.pause()
        }
    }
}
