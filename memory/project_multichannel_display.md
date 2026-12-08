---
name: project-multichannel-display
description: Design challenge — how to display many-channel modules (XM: 32ch, IT: 64ch) in the pattern grid
metadata:
  type: project
---

The pattern grid currently divides available width equally by channel count, which looks terrible for anything above ~8 channels. Needs a real solution.

**Why:** Sequence93 is a *player*, not a tracker — horizontal scrolling (the standard tracker UI) isn't a good fit. The user shouldn't need to navigate left/right to watch playback.

**Leading design candidate: multi-band / multi-staff wrapping**

Like sheet music. A fixed max channels per band (16 is a good starting point). Extra channels wrap to a new band below. All bands scroll together as a single vertical stream — one `draw()` pass in `PatternGridNSView`, no sync complexity.

Example: 32-channel XM → 2 bands of 16. 64-channel IT → 4 bands of 16.

Open questions before implementing:
1. **Channel headers**: one header row per band (stacked), or a single wrapping header?
2. **Band separator**: thin divider + vertical padding to signal "same moment in time"
3. **Channels per band**: fixed 16, or adaptive (fill window width at a min cell width, wrap the rest)?

**How to apply:** When implementing PatternGridNSView layout, replace the current equal-width division with the multi-band approach. Single NSView, compute `numBands = ceil(numChannels / bandsPerRow)`, row height = `numBands * singleRowHeight + bandGap * (numBands - 1)`.
