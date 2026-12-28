import SwiftUI

/// Toolbar controls for the pattern display: which visuals to show, and the
/// tracker grid or the timeline. Choosing a layout replaces the automatic preference.
struct PatternLayoutToolbar: ToolbarContent {
    /// Channels in the loaded module, or `nil` when nothing is loaded.
    let channelCount: Int?
    @AppStorage(PatternLayoutPreference.storageKey) private var preference = PatternLayoutPreference.automatic

    var body: some ToolbarContent {
        ToolbarItem {
            VisualsMenu()
                .help("Choose which visuals to show")
        }
        ToolbarItem {
            Picker("Pattern Layout", selection: showsTimeline) {
                Label("Tracker", systemImage: "rectangle.split.3x1")
                    .tag(false)
                Label("Timeline", systemImage: "rectangle.split.1x2")
                    .tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(channelCount == nil)
            .help("Show patterns as a vertical tracker grid or a horizontal timeline")
        }
    }

    private var showsTimeline: Binding<Bool> {
        Binding(
            get: { preference.showsTimeline(channelCount: channelCount ?? 0) },
            set: { preference = $0 ? .timeline : .tracker }
        )
    }
}
