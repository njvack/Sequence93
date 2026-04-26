# Sequence93 : A Modern Player for Retro Files : Design Document

Sequence93, or Seq93, is a player for Apple platforms for tracker-based music from the late 80s–late 90s demoscene — MOD, S3M, IT, and XM files primarily, with possible support for more esoteric formats later.

Initially planned for macOS, with hopeful expansions to iOS, iPadOS, CarPlay, and potentially tvOS and watchOS. Playlists and music files will be sync-able between platforms.

## Music Playing Library

SwiftMod — a pure-Swift tracker module player library, currently in development alongside Seq93. Referenced as a local Swift package from the Xcode project during co-development.

## Platform Targets

- **macOS**: 26 minimum. SwiftUI, SwiftData, CloudKit, and AVAudioEngine are all sufficiently mature here. We'll make something that looks nice with Liquid Glass.
- **iOS / iPadOS**: Whatever's current (26, maybe) when this work begins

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

1. S3M support (next format after MOD)
2. Per-file compatibility and mixer settings
3. More / richer visualizations
4. Named playlist management
5. CloudKit sync
6. iOS / iPadOS
7. CarPlay

### Layout Experimentation

The UI should be structured to make it easy to try different layouts. Prefer composable SwiftUI views with clear boundaries so sections (playlist, pattern view, visualizations, sample list) can be rearranged or resized without surgery.

## Architecture

### UI Framework and State Management

- **SwiftUI** throughout, with `NSViewRepresentable` escape hatches for the pattern view and custom visualizations where needed.
- **`@Observable`** classes for live playback state; **SwiftData** for persistence (queue, playlists, per-file settings).
- SwiftMod referenced as a **local Swift package** from the Xcode project during co-development.

### Audio Threading

The audio render block runs on a real-time CoreAudio thread. The rule: never block it, never let the UI touch it directly.

- **Triple buffer** (`TripleBuffer.swift` in SwiftModEngine): lock-free, wait-free handoff of audio sample data from render thread to UI. Uses atomics from Swift's `Synchronization` module. Three pre-allocated slots, single atomic exchange — no locks, no allocation in the hot path.
- **`VisualizationBuffers`** wraps multiple triple buffers: one per channel plus stereo L/R, fed by the render loop.
- **Playback position** (order, row, tempo, speed) is read as plain Int/Bool properties on `AudioSession`. Word-sized reads are atomic on ARM64 — no extra machinery needed.
- **UI polls** via `CADisplayLink` (available macOS 14+). Fires in sync with vsync, adapts to display refresh rate (including ProMotion 120Hz), and ensures visualization reads from the triple buffer happen exactly when the compositor is about to draw.
- `AudioSession` is `nonisolated final class: @unchecked Sendable` to prevent Swift 6 from inferring actor isolation on the render block (avoids the CoreAudio crash-on-audio-thread trap).

This architecture is already prototyped and working in `MacSeq`.

### Data Model and Persistence

**SwiftData** for all persistence. Clean Swift API, handles relationships, works well with `@Observable`.

Core model types:

- **`TrackerFile`** — a reference to a file on disk. Fields:
  - `contentHash: String` — SHA-256 of file contents. The stable, universal identity: same file on two devices has the same hash. Used as the CloudKit record key and foreign key for per-file settings.
  - `bookmark: Data` — security-scoped bookmark for sandbox-compatible file reopening. Device-local; each device stores its own.
  - `displayName: String` — for UI; derived from the file's internal name or filename.
  - `lastPlayedState` — last order/row, volume, etc.
- **`Playlist`** — ordered list of `TrackerFile` references. MVP uses a single unnamed instance; named playlists are phase 2.
- **`FileSettings`** *(phase 2)* — per-file compatibility and mixer settings, related to `TrackerFile` by hash.

File identity resolution: bookmark is the primary handle for reopening (it follows the file if it moves); hash detects if the file has been replaced with different content. Path is display-only.

**Schema versioning**: Use `VersionedSchema` and `SchemaMigrationPlan` from day one, even before the first migration is needed. Data outlives code — unversioned schemas become a liability the moment real user data exists. Lightweight migrations (adding optional properties) are handled automatically; structural changes need explicit migration stages with `willMigrate`/`didMigrate`. See: https://azamsharp.com/2026/02/14/if-you-are-not-versioning-your-swiftdata-schema.html

**Two-store split**: Use separate `ModelConfiguration` instances for synced data (metadata, settings, playlists — goes to CloudKit) and local-only data (bookmarks, device-specific state — never synced). This split is painful to retrofit; establish it from day one even before CloudKit is wired up.

**Sync-ready model constraints**:
- All synced model properties must be optional or have defaults (CloudKit records can arrive partially)
- Playlist ordering requires an explicit `position: Int` on a join model — SwiftData's CloudKit sync does not preserve array ordering
- Leave a clear attachment point on `TrackerFile` for the file data as a future `CKAsset` (files are small enough to sync; standard compression works well and is fast for MOD files)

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

- **Toolbar**: transport controls (play/pause/stop, position), song title, format, BPM, total length. Module metadata lives here — it's top-level data.
- **Left sidebar**: active playlist. `NavigationSplitView`.
- **Main content**: pattern view with channel header strip above pattern rows.
- **Right inspector**: sample list (`.inspector()` modifier). Contextual to the loaded file; active samples highlighted during playback.
- **Bottom strip**: visualization.

**Channel headers** get meaningful real estate (~60-80px): a scope or level meter, abbreviated current sample name, and current effect as readable text rather than hex (e.g. "slide ↑" rather than `1F3`). Effects that persist across rows should remain visible. This strip is the most visually lively part of the player.

**Channel count**: MOD is 4 channels (8-channel MODs are vanishingly rare). For future formats (S3M/IT with up to 32 channels), horizontal scrolling of the channel headers + pattern columns together is the plan. Not an MVP concern.

### Pattern View

Implemented as a SwiftUI `Canvas` (drawn directly, not composed from SwiftUI subviews). `Canvas` is the right tool here: the view redraws on every CADisplayLink tick and needs precise control over layout and color. Start with direct text drawing every frame; pre-rendering rows to images is a known optimization path if profiling shows it's needed.

**Cell format**: classic MOD notation — `C-3 01 1F3` (note, sample number, effect+parameter) in a monospace font. Empty cells dimmed rather than shown at full brightness. Note name, sample number, and effect each drawn in a distinct color for readability.

**Playhead**: fixed at the top of the pattern view, directly under the channel headers. Rows scroll upward as playback advances — future rows come from below, past rows disappear above. Feels like reading a score.

**Scrolling**: continuous and smooth across pattern and order boundaries. Pre-calculate the full order list (and total play time) when a module loads by running the sequencer without audio rendering — fast enough that caching is only needed if profiling shows otherwise. This also drives the accurate total-time display in the toolbar and makes the position scrubber trivial.

**Order boundaries**: marked with a thin divider row showing order number and pattern number (e.g. `Order 3 · Pattern 7`). The divider is purely visual — it takes no temporal space in the scrolling timeline.

**Order visual distinction**: subtle alternating background tint between orders so you can orient yourself at a glance.

### Visualizations

All visualizations drawn in `Canvas`, fed by `VisualizationBuffers` (per-channel and stereo L/R), updated via `CADisplayLink`.

**Channel headers** (per-channel, square-ish column): MVP is a small oscilloscope showing the channel's audio output. The more interesting later option is a **per-sample waveform with playhead** — draw the full PCM waveform of whichever sample is currently playing on that channel, with a marker showing the current read position. Playhead moves as the sample plays, jumps on loop, snaps to start on a new note trigger. Two rendering options:
- *Linear*: left-to-right waveform with a vertical playhead line
- *Radial*: waveform plotted around a circle (amplitude as radius deviation, angle as position in the sample), playhead as a radial line. Fits a square column well and is visually distinctive. Radial is just polar coordinate conversion on top of linear.

Requires `VisualizationBuffers` to expose per-channel sample position in addition to audio output.

**Bottom strip** (full-width stereo mix): MVP is a stereo oscilloscope (L and R waveforms). Later options: spectrum analyzer (needs FFT), spectrogram (scrolling waterfall), lissajous/vectorscope (L vs R on X/Y axes — shows stereo width beautifully).

**MVP**: per-channel oscilloscope in channel headers + stereo oscilloscope in bottom strip. Everything else is phase 3.

### Playlists

**MVP**: a single persistent unnamed queue. Files added by drag-and-drop from Finder or via file picker.

**Named playlists** (phase 2): multiple named playlists. **BBEdit-style persistence**: changes (reorders, additions, deletions) persist locally across app launches without an explicit save — closing the app is always safe. "Save" commits changes and syncs them if sync is enabled. "Save As…" duplicates the playlist under a new name. Export as `.m3u`.

**Playback order**: ordered or shuffled. Repeat-the-list toggle. After playing all tracks, stop unless repeat is on.

**Reordering**: drag to reorder items; Cmd-Up / Cmd-Down as keyboard alternative.

**Played indicator**: a subtle visual marker on tracks that have been played in the current pass through the list. On list repeat, either clear the indicators or use an incrementable play-count style indicator (TBD — worth trying both).

**Undo**: persistent across app restarts. Undo history is part of the playlist document and syncs with it on explicit save/sync — not continuously in the background. Each device accumulates its own undo history locally until it syncs.

**Sync conflicts**: when two devices have both made changes since the last sync, surface the conflict to the user rather than silently merging or clobbering. Conflicts should be rare (one person, multiple devices, typically editing from one at a time). Details TBD when sync is implemented.

**Media sync**: syncing a playlist syncs all its associated media files. Files are deduplicated in CloudKit by content hash — if multiple playlists reference the same file, or multiple devices already have it, it's stored once.

### File Settings

Settings are per-file and persist across loads, syncing with the file's metadata. There is also a global default applied to newly-loaded files.

**Compatibility**
- Tracker type: ProTracker / NoiseTracker / FastTracker / Auto-detect. Controls effect timing rules (tick 0 vs. tick 1+ firing) and period clamping behavior — the main source of playback correctness differences between formats.

**Mixer**
- Interpolation: Sinc (default) / Linear / None (Paula-like zero-order hold). Biggest impact on sound character.
- Paula low-pass filter emulation: off by default. Toggle for the authentic Amiga hardware sound.
- Stereo separation: MOD hard-pans channels LRRL. Default ~70-80% (100% can be fatiguing); blends toward center.
- PAL vs. NTSC clock: affects base pitch. Default PAL (most files assume it).

**Loop / playback**
- Play once vs. loop the module.

**UI**: a non-modal toolbar popover, accessible while playback continues. Settings changes take effect immediately so you can hear the difference in real time. Some basic settings may also appear in the inspector below the sample list, but the popover is the primary home.

**Heuristics** *(post-MVP)*: auto-detect tracker type and mixer settings from file metadata — the format tag at offset 1080 (`M.K.`, `FLT4`, `8CHN`, etc.), `mod.something` period-prefixed naming (ProTracker convention), channel count, and embedded tracker names in the header or sample fields. Run a detection pass at load time and apply as the default, overridable per-file.

### Bringing People Into the Scene

The Mod Archive (modarchive.org) has 250,000+ files and no obvious entry point — overwhelming for newcomers. The goal is to make Seq93 welcoming to both existing collectors and curious newcomers.

**Bundled starter content**: ship with 10-20 curated tracks representing the best of the era. Transforms first launch from "empty app, now what?" to an immediate listening experience. Copyright is a gray area (MODs were freely distributed but aren't technically public domain) — prioritize tracks with explicit free licenses via the Mod Archive, and consider reaching out to well-regarded composers directly. The demoscene community is generally enthusiastic. Composers worth investigating: Purple Motion, Skaven, Necros, and others whose work is likely to hook newcomers.

**Curated playlists**: genre/mood playlists ("melodic", "uptempo", "ambient", "chiptune-adjacent") address the overwhelm problem. Don't need to be in-app initially — a linked webpage or periodically-updated JSON is fine to start.

**Mod Archive API integration** *(later)*: the API is reasonably well-documented. A full in-app browser is a significant feature, but a lightweight "featured picks" shelf — curated by hand, backed by the API — is achievable earlier.

**Context surfacing**: when a file is loaded, show who made it, what year, what demo it was from, the composer's other work. The Mod Archive has this metadata. Most players just show sample names — human context makes it feel like music history rather than a file format exercise.

## Format Support Roadmap

Format support is sequenced by complexity and impact. Each format is implemented in SwiftMod first, then exposed in Seq93.

1. **MOD** — MVP. 4-channel PCM sample playback. No OPL3.
2. **S3M** (ScreamTracker 3) — next after MOD. PCM channels first; covers the vast majority of S3M files. OPL2/3 channels are optional in the format and rarely used — silence them initially with a UI note ("OPL channels not yet supported").
3. **XM** (FastTracker II) — after S3M. Purely sample-based; no OPL complications.
4. **IT** (Impulse Tracker) — after XM. OPL2 support exists in the format but is rarely used in practice; same deferred treatment as S3M.

**OPL3 emulation** *(deferred, post-S3M PCM)*: integrate **nuked-opl3** (gold-standard OPL3 emulator, written in C, callable via Swift C-interop). This is a contained integration task — no need to build FM synthesis from scratch. Implement once the S3M PCM path is solid and the integration point is clear. Covers OPL channels in both S3M and IT.
