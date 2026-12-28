# Sequence93 : A Modern Player for Retro Files : Design Document

Sequence93, or Seq93, is a player for Apple platforms for tracker-based music from the late 80s–late 90s demoscene — MOD, S3M, IT, and XM files primarily, with possible support for more esoteric formats later.

Initially planned for macOS, with hopeful expansions to iOS, iPadOS, CarPlay, and potentially tvOS and watchOS. Playlists and music files will be sync-able between platforms.

## Music Playing Library

**libopenmpt** (vendored source, BSD-licensed). Playing tracker formats correctly across MOD / S3M / XM / IT and 30+ others requires years of quirk-fixing that libopenmpt has already done — bug-for-bug tracker compatibility, mixer quality, IT envelopes, FC4, OPL channels, the works. It is what Cog, VLC's module plugin, and most serious modern players use.

libopenmpt is wrapped by **OpenMPTKit** (github.com/njvack/OpenMPTKit), a separate Swift package that vendors the libopenmpt source, carries a small patch exposing per-voice mixer state for visualizations, and provides a Swift 6 API (`Player`, `ModuleInfo`, `Module`). See OpenMPTKit's `README.md` and `docs/design.md` for the API, the patches and the rationale.

(An earlier plan was a from-scratch pure-Swift engine, SwiftMod. That's abandoned for Sequence93; it lives on in its own repo as a learning project.)

## Platform Targets

- **macOS**: 27 minimum. SwiftUI, SwiftData, CloudKit, and AVAudioEngine are all sufficiently mature here. We'll make something that looks nice with Liquid Glass.
- **iOS / iPadOS**: 27 minimum.
- **Language**: Swift 6 language mode, strict concurrency, warnings as errors. No back-compat for older OS versions.

## Distribution

- **macOS**: Direct download (notarized, not Mac App Store). No sandbox restrictions, no review gatekeeping. Mac App Store submission remains a future option — to keep it open, file access must use security-scoped bookmarks and `NSOpenPanel` from day one.
- **iOS / iPadOS**: App Store (no practical alternative for end-user distribution).
- **Business model**: Mac app free; iOS/iPadOS apps paid via subscription (if this ever becomes a real thing).

**Sync**: CloudKit. Works from non-MAS Mac apps (just requires the iCloud entitlement) and is the simplest path to cross-device playlist and settings sync. Ensembles is a fallback if CloudKit becomes a problem.

## MVP Scope

The MVP is a macOS-only, MOD-only player that feels like a real app rather than a demo.

### In

- Drag-and-drop or file picker to load files
- Basic playback: play, pause, stop, order navigation
- Player view: song name, sample list, pattern display with scrolling playhead
- At least one simple visualization (oscilloscope) — a little vis lifts the spirits
- Single persistent unnamed queue — enough to queue things up without full playlist management
- Persistent state: remember last-played file and position

### Out (roadmap order)

1. More / richer visualizations
1. CloudKit sync
1. iOS / iPadOS
1. CarPlay
1. tvOS

### Layout Experimentation

The UI should be structured to make it easy to try different layouts. Prefer composable SwiftUI views with clear boundaries so sections (playlist, pattern view, visualizations, sample list) can be rearranged or resized without surgery.

## Architecture

### UI Framework and State Management

- **SwiftUI** throughout, with `NSViewRepresentable` escape hatches for the pattern view and custom visualizations where needed.
- **`@Observable`** classes for live playback state; **SwiftData** for persistence (queue, playlists, per-file settings).
- Playback via OpenMPTKit (vendored, patched libopenmpt) — see Music Playing Library above

### Audio Threading

The audio render block runs on a real-time CoreAudio thread. The rule: never block it, never allocate on it, never let the UI touch it directly.

- **`AVAudioEngine`** drives playback. libopenmpt renders float PCM straight into an `AVAudioSourceNode` callback buffer — no intermediate staging in Swift.
- **OpenMPTKit's `Player`** owns that source node. Control calls (play, pause, seek, settings) are queued and drained by the render callback with a try-lock, so the audio thread never blocks.
- **State for the UI**: the render callback stores one snapshot per libopenmpt tick (order, row, tick, tempo, per-channel VU, per-voice state). `player.state` returns the snapshot that is *audible now*, compensating for output latency and extrapolating the playhead within the tick. The UI just polls it once per frame.
- **Events for app logic**: `player.events` is an `AsyncStream<PlaybackEvent>` (row changes, seeks, pause/resume, end of song), delivered in order when audible, never dropped.
- **UI polls** via `CADisplayLink`, in sync with vsync. On macOS, obtain it via `NSScreen.displayLink(target:selector:)` or `NSView.displayLink(target:selector:)` — the `CADisplayLink(target:selector:)` initializer is iOS-only.
- Types that own a render block are `nonisolated final class: @unchecked Sendable` so Swift 6 doesn't infer actor isolation on the render closure (avoids the crash-on-audio-thread trap).
- **Stereo waveform** for the bottom-strip scope isn't part of `PlaybackState` yet; it needs a lock-free handoff (e.g. a triple buffer) from the render callback.

### Data Model and Persistence

**SwiftData** for all persistence. Clean Swift API, handles relationships, works well with `@Observable`.

Core model types:

- **`TrackerFile`** — a song in the library. Fields:
  - `contentHash: String` — SHA-256 of file contents. The stable, universal identity: same file on two devices has the same hash. Used as the CloudKit record key and foreign key for per-file settings.
  - `bookmark: Data` — security-scoped bookmark for sandbox-compatible file reopening. Device-local; each device stores its own.
  - `displayName: String` — for UI; derived from the file's internal name or filename.
  - `lastPlayedState` — last order/row, volume, etc.
- **`TrackerFileData`** — the library's own copy of a file, found by content hash. It's a separate record so that listing songs doesn't read their data, and big ones are stored outside the database (SwiftData external storage), which CloudKit will sync as assets.
- **`Playlist`** — ordered list of `TrackerFile` references, as last saved. The unnamed one is the queue. `identifier` is the same on every device.
- **`PlaylistDraft`** — a named playlist's unsaved changes: its songs' content hashes, in order. It's in the local store, so when syncing arrives only saved changes will sync.
- **`FileSettings`** *(phase 2)* — per-file compatibility and mixer settings, related to `TrackerFile` by hash.

Songs play from the library's copy if there is one, so moving, changing or deleting the original doesn't affect them. The bookmark says where the original is, for Show in Finder and exported playlists. Path is display-only.

- Adding a file copies it in. Songs without a copy are copied in at launch.
- Copying is on by default and can be turned off in the Settings window's Library tab. That leaves existing copies in use; songs without one play from their originals. Turning it back on copies in what's missing.
- The Library tab shows how much space the copies take. When copying is off, Clear Saved Songs deletes copies, except where the original can't be found or has changed, because then the copy is the only one.
- A small drive icon in the song lists marks songs that have a copy.
- A song with no copy whose original can't be found stays in the library and its lists, dimmed. It's tried again at each launch and when played, and adding the file again fixes it.
- If an original was changed before it could be copied, the song plays the changed file, as it did before there were copies, but the library doesn't keep that as its copy.
- Copies stay when a song is removed from every list, as its settings do. That's on purpose.

**Schema versioning**: Use `VersionedSchema` and `SchemaMigrationPlan` from day one, even before the first migration is needed. Data outlives code — unversioned schemas become a liability the moment real user data exists. Lightweight migrations (adding optional properties) are handled automatically; structural changes need explicit migration stages with `willMigrate`/`didMigrate`. See: https://azamsharp.com/2026/02/14/if-you-are-not-versioning-your-swiftdata-schema.html

**Two-store split**: Use separate `ModelConfiguration` instances for synced data (metadata, settings, playlists — goes to CloudKit) and local-only data (bookmarks, device-specific state — never synced). This split is painful to retrofit; establish it from day one even before CloudKit is wired up.

**Sync-ready model constraints**:
- All synced model properties must be optional or have defaults (CloudKit records can arrive partially)
- Playlist ordering requires an explicit `position: Int` on a join model — SwiftData's CloudKit sync does not preserve array ordering
- No unique constraints. Two devices can each add the same song, so duplicates have to be merged by content hash
- Relationships must be optional. `Playlist.entries` isn't yet

## Design Language

Seq93 should feel like a professional app without being boring. Of the standard Apple pro app space, it draws most from Logic Pro's design dialect — but it's a player, not a tracker. Using it should feel more like operating a nice piece of hi-fi equipment than sitting down at a DAW.

Visually, Seq93 should have subtle nods toward demoscene-era design while feeling at home on a modern Mac. No simulated spraypaint or aggressively metal edges — something you can look at or have in the background without it driving you nuts.

**Typography**: TBD — SF Pro/Compact/Mono, or a licensed pixel font. Worth experimenting.

**Color**: a palette with a nod to the Amiga — a 32- or 64-entry palette. Starting point: https://lospec.com/palette-list/amiga-pixels-64

### Window Structure

```
┌─────────────────────────────────────────────────────────────┐
│  toolbar: transport · song title · format · bpm · length    │
├─────────────┬───────────────────────────────┬───────────────┤
│             │ [ch1 scope] [ch2] [ch3] [ch4] │               │
│  Playlist   │ ──────────────────────────────│  Sample list  │
│  (left      │ pattern rows + playhead       │  (right       │
│  sidebar)   │                               │  inspector)   │
├─────────────┴───────────────────────────────┴───────────────┤
│  visualization                                              │
└─────────────────────────────────────────────────────────────┘
```

- **Toolbar**: transport controls (play/pause/stop, position), song title, format, BPM, total length. Module metadata lives here — it's top-level data. When the main column is too narrow for all of it, the format, BPM and order are left out so the playback buttons stay visible.
- **Left sidebar**: the queue and playlists, and below them the songs in the selected one. `NavigationSplitView`.
- **Main content**: pattern view with channel header strip above pattern rows.
- **Right inspector**: sample list (`.inspector()` modifier). Contextual to the loaded file; active samples highlighted during playback. Each sample has a small spectrogram; see "Sample strips". When the pane is wider than 240 points, samples are in two columns, numbered down the first and then the second; narrower, they're in one.
- **Bottom strip**: visualization.

**Player State window** (Window menu, ⌥⌘I): a second window with the player's internals, updated 30 times a second: the sequencer's position, and two rows per channel with libopenmpt's mixer state and sound chip registers. Samples are mixed in software, so there's no chip to read; registers are worked out from the voice state and labeled as derived.
- The rows are fixed: 1, 1+, 2, 2+ and so on. The + row is an earlier note of that channel that is still sounding: for a while with IT's new note actions, or for a few milliseconds in other formats, while libopenmpt fades it out to avoid a click. If a channel has several, the row shows the loudest and how many there are.
- Amiga formats with up to four channels show Paula's registers. Sample addresses are made up, with samples laid end to end from 0.
- Everything else shows the Gravis Ultrasound's, because it was the DOS card with registers per sample voice. A Sound Blaster only got the finished mix.
- AdLib instruments in S3Ms play on an emulated OPL3 chip, so those registers are real (OpenMPTKit's `07-opl-registers.patch`).

**Channel headers** show the sample the channel last played, its effect as readable text rather than hex (e.g. "slide ↑ 3" rather than `103`), a scope and a level meter. An effect stays, dimmed, until the channel's next note. This strip is the most visually lively part of the player.

**Channel count**: MOD is 4 channels (8-channel MODs are vanishingly rare). S3M/XM/IT can have 32–64 channels, which the vertical grid can't show legibly. For those there's a second layout, the **timeline**: time runs left to right like Logic or GarageBand, one lane per channel, music scrolling past a fixed playhead, so every channel stays on screen without navigating. See "Timeline layout" below and `docs/notes/multichannel-display.md`.

### Pattern View

Drawn directly, not composed from SwiftUI subviews: the view redraws on every CADisplayLink tick and needs precise control over layout and color. Currently an `NSView` (`PatternGridNSView`) wrapped in `NSViewRepresentable`; a SwiftUI `Canvas` is the alternative if it proves fast enough. Start with direct text drawing every frame; pre-rendering rows to images is a known optimization path if profiling shows it's needed.

**Cell format**: classic MOD notation — `C-3 01 1F3` (note, sample number, effect+parameter) in a monospace font. Empty cells dimmed rather than shown at full brightness. Note name, sample number, and effect each drawn in a distinct color for readability.

**Playhead**: fixed at the top of the pattern view, directly under the channel headers. Rows scroll upward as playback advances — future rows come from below, past rows disappear above. Feels like reading a score.

**Scrolling**: continuous and smooth across pattern and order boundaries. Pre-calculate the full order list (and total play time) when a module loads by running the sequencer without audio rendering — fast enough that caching is only needed if profiling shows otherwise. This also drives the accurate total-time display in the toolbar and makes the position scrubber trivial.

**Order boundaries**: marked with a thin divider row showing order number and pattern number (e.g. `Order 3 · Pattern 7`). The divider is purely visual — it takes no temporal space in the scrolling timeline.

**Order visual distinction**: every other order has a very dark grey background, so you can see where one pattern ends and the next begins. The tracker grid, like the timeline, follows the song's real play order (`PatternView/TrackerRows.swift`), so the rows above and below a boundary are the ones that play before and after it.

### Timeline layout

The second pattern layout (`PatternView/TimelinePatternView.swift`), chosen in the toolbar or View > Pattern Layout. Automatic, the default, uses it above 8 channels and the tracker grid otherwise.

- **Lanes**: one per channel. Height is the view's height divided by the channel count, between 14 and 120 pt; the lanes scroll vertically only if even 14 pt doesn't fit.
- **Cells**: each row is a column of real tracker cells, not a piano roll. Tall lanes stack note / instrument / effect in the usual colors; short lanes show the note with a dot for an effect. Zoom (⌘= / ⌘− / ⌘0) changes column width; columns too narrow for text show a mark per note.
- **Playhead**: fixed 30% from the left, moving smoothly between rows from tick progress (snapping to rows with Reduce Motion). Played columns dim.
- **Order**: columns follow the song's real play order from OpenMPTKit's `SongTimeline` (breaks, jumps and pattern loops applied), so the view shows what's coming, not just the current pattern. Order boundaries get a line and an `Order 3 · Pattern 6` label in the ruler, with alternating tints.
- **Gutter**: the same things as the channel headers, on the left of each lane. Lanes of 28 pt or more give the sample name its own line, with the channel number and effect above it; shorter ones have one line with the number and name. The scope is below the text where there's room (47 pt or more), otherwise faint and behind it.

### Visualizations

All visualizations are drawn per frame (via `CADisplayLink`) from `Player.state` — per-channel VU and per-voice state — plus the stereo output.

**Turning visuals off**: channel scopes, level meters and sample spectrograms each have a toggle in the toolbar's Visuals menu and in View > Visuals. All are on by default, and the choice applies to every song. New visuals get a toggle there too.

**Channel scopes** (`PatternView/ScopeTrace.swift`): the next 20 ms of what the channel's voices play, starting where the wave rises through zero so steady notes stand still. The player only has the mixed output, so this reads the samples from each voice's position, pitch and volume. Filters aren't in it, and AdLib voices show a flat line. A more interesting later option is a **per-sample waveform with playhead** — draw the full PCM waveform of whichever sample is currently playing on that channel, with a marker showing the current read position. Playhead moves as the sample plays, jumps on loop, snaps to start on a new note trigger. Two rendering options:
- *Linear*: left-to-right waveform with a vertical playhead line
- *Radial*: waveform plotted around a circle (amplitude as radius deviation, angle as position in the sample), playhead as a radial line. Fits a square column well and is visually distinctive. Radial is just polar coordinate conversion on top of linear.

Sample position, loop points and increment per voice are already available in `PlaybackState.voices`. The waveform itself is `ModuleInfo.sampleData(_:)`.

**Sample strips** (inspector, `Inspector/SampleStrip.swift`): under each sample's name, a spectrogram of the whole sample, with a vertical line in the channel's color wherever a channel is playing it. Lines fade with the note's volume, and background (NNA) voices are fainter.
- Spectrograms are computed once per song, off the main actor. They're drawn in one neutral color so the lines stand out.
- Samples too short for a spectrogram, often a single cycle of a wave, show a waveform.
- A loop shorter than 1/15 second goes around too fast to follow, so once a voice is in one, the whole loop lights up instead of a line.
- With Reduce Motion, the whole strip lights up instead of a moving line.
- Channel colors repeat after 8 channels.

**Bottom strip** (full-width stereo mix): MVP is a stereo oscilloscope (L and R waveforms). Later options: spectrum analyzer (needs FFT), spectrogram (scrolling waterfall), lissajous/vectorscope (L vs R on X/Y axes — shows stereo width beautifully).

**MVP**: per-channel oscilloscope in channel headers + stereo oscilloscope in bottom strip. Everything else is phase 3.

### Playlists

**Queue**: a single persistent unnamed list, always there. Files added by drag-and-drop from Finder or via file picker.

- Opening files (File > Open, Finder, the Dock icon, a drop on the window) appends them to the queue and shows it. If nothing is playing, the first one plays; otherwise the current song carries on. A drop on the songs in the sidebar goes into the list shown, where it lands. Folders add every module inside them.
- There is no library view.
- When a song ends, the next one plays. Songs with no copy in the library whose files can't be found are skipped and dimmed.
- Repeat one goes around forever from the song's loop point, whatever its loop settings say.
- Removing the playing song from the queue doesn't stop it.
- On launch, the last song is loaded, paused, where it was.
- For now undo covers the current session only.

**Named playlists**: multiple named playlists. **BBEdit-style persistence**: changes (reorders, additions, deletions) persist locally across app launches without an explicit save — closing the app is always safe. "Save" commits changes and syncs them if sync is enabled. "Save As…" duplicates the playlist under a new name. Export as `.m3u`.

- The queue is a list like the others, except that it has no name, saves itself and can't be deleted.
- Playing a song from any list carries on through that list. Looking at or editing another list doesn't change what's playing, and there's no copying into the queue. Edits to the list that's playing take effect right away.
- Adding files to a playlist doesn't start playing them.
- "Edited" in the sidebar marks a playlist with unsaved changes. Revert to Saved drops them, and can be undone.
- Save As makes the new playlist from what's on screen and leaves the original, with any unsaved changes, alone. On the queue it's how to turn the queue into a playlist.
- Making, renaming and deleting a playlist happen at once, not on Save. Deleting asks first, because it can't be undone. The song that's playing carries on, and playback stops after it.
- Undoing an edit shows the list it was made in.
- Exported files have full paths to the originals, so songs whose originals are gone are left out and the playlist works on this Mac only. There's no import yet: the sandbox doesn't let the app open files just because a playlist names them.

**Playback order**: ordered or shuffled. Repeat-the-list toggle. After playing all tracks, stop unless repeat is on.

**Reordering**: drag to reorder items; Cmd-Up / Cmd-Down as keyboard alternative.

**Played indicator**: a subtle visual marker on tracks that have been played in the current pass through the list. On list repeat, either clear the indicators or use an incrementable play-count style indicator (TBD — worth trying both).

**Undo**: persistent across app restarts. Undo history is part of the playlist document and syncs with it on explicit save/sync — not continuously in the background. Each device accumulates its own undo history locally until it syncs.

**Sync conflicts**: when two devices have both made changes since the last sync, surface the conflict to the user rather than silently merging or clobbering. Conflicts should be rare (one person, multiple devices, typically editing from one at a time). Details TBD when sync is implemented.

**Media sync**: syncing a playlist syncs all its associated media files. Files are deduplicated in CloudKit by content hash — if multiple playlists reference the same file, or multiple devices already have it, it's stored once.

### File Settings

Settings are per-file and persist across loads, syncing with the file's metadata. There is also a global default applied to newly-loaded files.

**Compatibility**
- libopenmpt auto-detects the source tracker from file contents and applies the correct quirk set. There is no user-facing tracker-type override (libopenmpt intentionally doesn't expose one). Per-file overrides are not available; the heuristics are better than guessing anyway.

**Mixer** (maps to libopenmpt render params and `ctl_set_*` keys)
- Interpolation: Sinc windowed (default) / Cubic / Linear / Nearest. Biggest impact on sound character. (`INTERPOLATIONFILTER_LENGTH`)
- Paula / Amiga filter emulation: off by default. When on, MOD files use a Paula chip filter model — genuinely changes the sound. (`render.resampler.emulate_amiga`, `emulate_amiga_type`: `a500` / `a1200` / `unfiltered` / `auto`)
- Stereo separation: MOD hard-pans channels LRRL, which is tiring on headphones. A slider from mono (0%) to as written (100%) blends toward the center. The default is 75%. It's edited in the Settings window's Sound tab and applies to every song without its own setting (toolbar Song Settings popover, Playback > Song Settings…), stored on `TrackerFile`. (`STEREOSEPARATION_PERCENT`; libopenmpt also goes up to 200, extra wide, which we don't offer)
- Volume: songs are brought to about the same loudness (-18 LUFS, as in ReplayGain 2), which can be turned off in the Settings window's Sound tab. Each file is measured once, in the background after it joins the queue, by playing its main song through silently. Boosts stop at 12 dB or where the song would clip. The Song Settings popover adds up to 12 dB either way to one song, on top of that. Both are stored on `TrackerFile`. (`MASTERGAIN_MILLIBEL`)
- Volume ramping: controls anti-click smoothing. (`VOLUMERAMPING_STRENGTH`, -1=default)
- Tempo / pitch factor: independent adjustment. (`play.tempo_factor`, `play.pitch_factor`)

**Loop / playback**
- A song has one loop point. The settings say what happens there: play the looping section N more times and then fade out over X seconds (0 stops dead), or loop forever.
- The default is one repeat and an 8-second fade. It's edited in the Settings window and applies to songs that were written to loop, meaning they jump back or restart after an intro. Songs that run off the end of their order list play once.
- Any song can have its own settings (toolbar Song Settings popover, Playback > Song Settings…), stored on `TrackerFile`. Those apply even to songs that end.
- Editing either shows the resulting length of the loaded song. The toolbar's total time and scrubber include the repeats and the fade; for a song that loops forever they cover one time through.

**Subsongs**
- One file can hold several pieces of music (a game's title theme, level music and jingles). A file plays its first subsong, the main song, unless the user picks another. When the subsong ends, the queue moves on to the next file.
- The picker is in the toolbar next to the song details, and in the Playback menu. It only appears when a file has more than one. Each choice shows its name, if it has one, and the length of one time through.
- The title, length, scrubber, order navigation and timeline all cover the chosen subsong only.
- The choice isn't a file setting: playing the file again starts with the main song. It is part of the last-played position, so relaunching comes back to it.
- Loop settings are per file and apply to all its subsongs. A subsong that ends by running into another has no loop point and plays once; Repeat One starts it over.

**UI**: a non-modal toolbar popover, accessible while playback continues. Settings changes take effect immediately so you can hear the difference in real time. Some basic settings may also appear in the inspector below the sample list, but the popover is the primary home.

**Heuristics** *(post-MVP)*: auto-suggest mixer settings based on file metadata surfaced by libopenmpt (`openmpt_module_get_metadata` keys: `tracker`, `type`, `originaltype`). For example, default to Paula emulation for files detected as ProTracker MODs, sinc for XM/IT. Apply as a default, overridable per-file.

### Bringing People Into the Scene

The Mod Archive (modarchive.org) has 250,000+ files and no obvious entry point — overwhelming for newcomers. The goal is to make Seq93 welcoming to both existing collectors and curious newcomers.

**Bundled starter content**: ship with 10-20 curated tracks representing the best of the era. Transforms first launch from "empty app, now what?" to an immediate listening experience. Copyright is a gray area (MODs were freely distributed but aren't technically public domain) — prioritize tracks with explicit free licenses via the Mod Archive, and consider reaching out to well-regarded composers directly. The demoscene community is generally enthusiastic. Composers worth investigating: Purple Motion, Skaven, Necros, and others whose work is likely to hook newcomers.

**Curated playlists**: genre/mood playlists ("melodic", "uptempo", "ambient", "chiptune-adjacent") address the overwhelm problem. Don't need to be in-app initially — a linked webpage or periodically-updated JSON is fine to start.

**Mod Archive API integration** *(later)*: the API is reasonably well-documented. A full in-app browser is a significant feature, but a lightweight "featured picks" shelf — curated by hand, backed by the API — is achievable earlier.

**Context surfacing**: when a file is loaded, show who made it, what year, what demo it was from, the composer's other work. The Mod Archive has this metadata. Most players just show sample names — human context makes it feel like music history rather than a file format exercise.

**Discovery** *(exploring)*: finding unheard songs from ones a person likes. See `docs/notes/discovery.md` for the archives, their terms, the available metadata and possible first experiments.

## Format Support Roadmap

libopenmpt already handles all of these; the roadmap is about UI, testing, and file-settings exposure — not reimplementing format parsers.

1. **MOD** — MVP. 4-channel PCM. libopenmpt auto-detects ProTracker / NoiseTracker / FastTracker variants and applies the correct quirk set.
2. **S3M** (ScreamTracker 3) — PCM channels cover the vast majority of files. libopenmpt handles OPL channels too; expose them once the PCM path is solid.
3. **XM** (FastTracker II) — purely sample-based; straightforward.
4. **IT** (Impulse Tracker) — includes NNAs, envelopes, resonant filters, compressed samples. libopenmpt handles all of it.

**OPL3 / Adlib channels**: libopenmpt includes OPL emulation internally (no need to vendor nuked-opl3 separately). OPL channels in S3M and IT work out of the box.
