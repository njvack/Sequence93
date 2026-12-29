import MediaPlayer

/// Media keys, headphone buttons and the Now Playing panel in Control Center.
final class NowPlayingCenter {
    nonisolated enum Command: Sendable {
        case play
        case pause
        case togglePlayPause
        case next
        case previous
        case seek(seconds: Double)
    }

    typealias Handler = @MainActor @Sendable (Command) -> Void

    /// Starts sending commands to `handler`. Call once.
    func start(handler: @escaping Handler) {
        let center = MPRemoteCommandCenter.shared()
        add(.play, to: center.playCommand, handler)
        add(.pause, to: center.pauseCommand, handler)
        add(.togglePlayPause, to: center.togglePlayPauseCommand, handler)
        add(.next, to: center.nextTrackCommand, handler)
        add(.previous, to: center.previousTrackCommand, handler)
        center.changePlaybackPositionCommand.addTarget { @Sendable event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let seconds = event.positionTime
            Task { @MainActor in handler(.seek(seconds: seconds)) }
            return .success
        }
    }

    func update(title: String, artist: String, duration: Double, elapsed: Double, isPlaying: Bool) {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        center.playbackState = isPlaying ? .playing : .paused
    }
}

// MARK: - Private

private extension NowPlayingCenter {
    // The system doesn't promise to call back on the main thread, so the
    // closures are @Sendable and hop.
    func add(_ command: Command, to remote: MPRemoteCommand, _ handler: @escaping Handler) {
        remote.addTarget { @Sendable _ in
            Task { @MainActor in handler(command) }
            return .success
        }
    }
}
