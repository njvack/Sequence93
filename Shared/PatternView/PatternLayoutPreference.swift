import Foundation

/// Which pattern display the user wants: the classic vertical tracker grid,
/// the horizontal timeline, or whichever suits the module.
enum PatternLayoutPreference: String, CaseIterable, Identifiable {
    case automatic
    case tracker
    case timeline

    static let storageKey = "patternLayout"

    var id: String { rawValue }

    /// Whether a module with `channelCount` channels shows the timeline.
    /// Automatic picks it for modules with more channels than the tracker
    /// grid can show legibly.
    func showsTimeline(
        channelCount: Int,
        maxTrackerChannels: Int = TimelineLayout.automaticTimelineChannelThreshold
    ) -> Bool {
        switch self {
        case .automatic:
            channelCount > maxTrackerChannels
        case .tracker:
            false
        case .timeline:
            true
        }
    }
}
