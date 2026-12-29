import OpenMPTKit
import SwiftUI

/// The pattern display for the loaded module: the vertical tracker grid with
/// its channel headers, or the horizontal timeline, per the user's layout
/// preference.
struct PatternArea: View {
    let info: ModuleInfo
    let subsong: Int
    /// With more channels than this, the automatic layout is the timeline.
    var maxTrackerChannels = TimelineLayout.automaticTimelineChannelThreshold
    @AppStorage(PatternLayoutPreference.storageKey) private var preference = PatternLayoutPreference.automatic
    @AppStorage(TimelineLayout.zoomStorageKey) private var zoom = TimelineLayout.defaultZoom
    @AppStorage(VisualsPreference.channelScopesKey) private var showsScopes = true
    @AppStorage(VisualsPreference.levelMetersKey) private var showsMeters = true
    /// For the scopes, by 1-based sample number. Empty until they're read.
    @State private var waveforms: [Int: [Float]] = [:]

    private struct WaveformsID: Equatable {
        let info: ObjectIdentifier
        let isNeeded: Bool
    }

    var body: some View {
        let showsTimeline = preference.showsTimeline(
            channelCount: info.numChannels,
            maxTrackerChannels: maxTrackerChannels
        )
        Group {
            if showsTimeline {
                TimelinePatternView(
                    info: info,
                    subsong: subsong,
                    zoom: zoom,
                    waveforms: waveforms,
                    showsScopes: showsScopes,
                    showsMeters: showsMeters
                )
            } else {
                VStack(spacing: 0) {
                    ChannelHeaderView(
                        info: info,
                        waveforms: waveforms,
                        showsScopes: showsScopes,
                        showsMeters: showsMeters
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    PatternGridView(info: info, subsong: subsong)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusedSceneValue(\.showsPatternTimeline, showsTimeline)
        .task(id: WaveformsID(info: ObjectIdentifier(info), isNeeded: showsScopes)) {
            waveforms = [:]
            guard showsScopes else {
                return
            }
            let loaded = await SampleData.monoWaveforms(in: info)
            if !Task.isCancelled {
                waveforms = loaded
            }
        }
    }
}
