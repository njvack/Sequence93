import CoreGraphics
import Foundation
import OpenMPTKit

extension PlaybackState {
    /// The louder side of a channel's level, 0...1, for a meter.
    func level(ofChannel channel: Int) -> CGFloat {
        guard channelVU.indices.contains(channel) else {
            return 0
        }
        return CGFloat(min(max(channelVU[channel].left, channelVU[channel].right), 1))
    }
}
