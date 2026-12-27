# Multi-channel pattern display

Status: decided; the timeline layout is implemented (see DESIGN.md, "Timeline layout").

The vertical pattern grid divides its width by the channel count, which looks terrible above about 8 channels.

**Rejected: tracker-style horizontal scrolling of channels.** Sequence93 is a player, not a tracker; the user shouldn't have to navigate left and right to watch playback.

**Considered: multi-band wrapping.** Like staves in sheet music: up to 16 channels per band, extra channels wrapping into bands below, all scrolling together. It keeps the vertical layout but makes each row tall and splits a moment in time across bands.

**Chosen: a horizontal timeline beside the tracker grid.** Time runs left to right, one lane per channel, and the music scrolls itself past a fixed playhead, so no channel navigation is needed. This is different from tracker horizontal scrolling: the time axis moves, not the channel axis. Wide, high-resolution screens make it practical. The tracker grid stays for few-channel modules, where the classic vertical view is part of the charm; the Automatic layout switches above 8 channels.

Mockups compared a piano-roll rendering with real tracker cells; Nate preferred cells.
