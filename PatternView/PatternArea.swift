import OpenMPTKit
import SwiftUI

/// The pattern display for the loaded module: the vertical tracker grid with
/// its channel headers, or the horizontal timeline, per the user's layout
/// preference.
struct PatternArea: View {
    let info: ModuleInfo
    let subsong: Int
    @AppStorage(PatternLayoutPreference.storageKey) private var preference = PatternLayoutPreference.automatic
    @AppStorage(TimelineLayout.zoomStorageKey) private var zoom = TimelineLayout.defaultZoom

    var body: some View {
        let showsTimeline = preference.showsTimeline(channelCount: info.numChannels)
        Group {
            if showsTimeline {
                TimelinePatternView(info: info, subsong: subsong, zoom: zoom)
            } else {
                VStack(spacing: 0) {
                    ChannelHeaderView(info: info)
                        .frame(height: 72)
                    PatternGridView(info: info)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusedSceneValue(\.showsPatternTimeline, showsTimeline)
    }
}
