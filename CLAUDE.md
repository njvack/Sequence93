# Sequence93

A macOS (and eventually iOS/iPadOS) player for tracker module files (MOD, S3M, XM, IT) from the demoscene era. See `DESIGN.md` for the full design document. Targets macOS 27 (and iOS 27 later) minimum, Swift 6 language mode with strict concurrency. No back-compat for older OS versions.

## Project Layout

```
Sequence93.xcodeproj/     Xcode project (repo root is the project root), with a Mac and an iOS app target
Shared/                   Compiled into both apps
  App/                    Which files the app opens, errors
  Audio/                  AudioEngine (AVAudioEngine host for OpenMPTKit's Player), PlayerSession (@Observable UI state), loudness measurement
  Queue/                  PlaylistStore (the queue and named playlists), SongList (one list and its edits), PlayOrder (what plays next), QueuePlayer (every control goes through here)
  Transport/              Scrubber, loop and sound settings, subsong picker, media keys, order navigation
  Inspector/              Song inspector (samples, instruments, message)
  PlayerState/            Player State view (voices, and Paula, Ultrasound or AdLib registers)
  PatternView/            Pattern grid, timeline and channel headers, drawn with Core Graphics (CanvasDrawing)
  Persistence/            SwiftData models, two-store config, TrackLibrary (import, bookmarks, last position), SongFolder (copies of songs in a folder the user picks), PlaylistSync and SettingsSync (playlists and song settings as files in it)
  Design/                 Palette, colors, typography, glass materials
  Assets.xcassets
Mac/                      The Mac app: windows, menus, toolbar, sidebar, Settings window, panels, AppDelegate (Finder opens, Dock menu)
iOS/                      The iPhone and iPad app: screens, mini player, AudioSession (background audio, interruptions)
QuickLook/                The Mac app's Quick Look extension: previews in Finder, with playback
Tests/                    Swift Testing unit tests: Shared/ runs for both apps, Mac/ for the Mac app
Sequence93UITests/        Not used yet
design_files/             Design-system exploration (CSS, previews, UI kits)
DESIGN.md                 Product and architecture design document
docs/notes/               Design notes on open problems
```

`Shared/`, `Mac/`, `iOS/`, `QuickLook/` and the test folders are Xcode synchronized folders: new files there join their targets without editing the project file. The exception is the Quick Look extension, which compiles only the files it needs from `Shared/` and `Mac/`. They're ticked one by one in Xcode's Target Membership, so when a file it uses starts to depend on a new one, tick that too. `Mac/` and `iOS/` have the same feature folders as `Shared/`. A type both apps need in different forms, such as `CanvasView` or `BookmarkOptions`, has a version with the same name in each, so shared code needs no `#if` beyond imports. If you do have to edit `project.pbxproj` by hand, keep it in Xcode's order, or Xcode will rewrite it the next time it's opened: sections alphabetical, and the objects in each section sorted by their ID. Leave the order inside lists such as `children` alone.

The Xcode project references OpenMPTKit as a local Swift package at `../OpenMPTKit`, so the two repos must be checked out side by side.

## Docs

- `DESIGN.md` — product and architecture design document. Read it before changing UI structure, persistence or the audio pipeline.
- `docs/style-guide.md` — how we write code: values, file organization, composition, threading, and UI conventions. Read it before writing code; follow it for new code without refactoring old code just to match.
- `docs/library-folder.md` — what's in the songs folder: layout, file formats and sync rules. Keep it in step with the code.
- `docs/notes/` — smaller design notes on open problems (e.g. `multichannel-display.md`). Add a note here when a design question is worked through but not yet implemented.
- OpenMPTKit's `README.md` and `docs/` cover the playback engine, the libopenmpt patches, and tracker concepts (`docs/tracker-primer.md`).

## MVP Scope

The Mac app comes first; the iOS app is an early version. Key features:
- Drag-and-drop / file picker to load files
- Play, pause, stop, order navigation
- Pattern view with scrolling playhead
- Per-channel oscilloscope visualizations
- A persistent unnamed queue, and named playlists
- Persistent last-played state

Out of MVP scope: tvOS and other operating systems

## Architecture

### Playback Engine

All playback goes through **OpenMPTKit** (github.com/njvack/OpenMPTKit), a Swift package wrapping a vendored, lightly patched libopenmpt. libopenmpt plays MOD, S3M, XM, IT, MTM, FC and ~30 more formats with decades of quirk-fixing behind it. Don't reimplement format parsing or mixing in the app.

OpenMPTKit gives three layers:
- `Player` (`Sendable`): real-time playback via an `AVAudioSourceNode`. Control calls are queued; `player.state` returns latency-compensated `PlaybackState` (order, row, tick, VU, per-voice state) for the UI to poll; `player.events` is an `AsyncStream<PlaybackEvent>` for app logic.
- `ModuleInfo` (`Sendable`): metadata, order list and pattern data.
- `Module` / `Renderer` (not `Sendable`): single-owner, low level.

Per-voice synthesis state (sample, position, frequency, volume, envelopes) comes from OpenMPTKit's `02-voice-state.patch` to libopenmpt, exposed as `PlaybackState.voices`. That's the data source for channel scopes and sample-playhead visualizations.

In the app: `Shared/Audio/AudioEngine.swift` owns the `AVAudioEngine` and swaps one `Player`'s source node in per loaded file (re-reading output latency on configuration changes). `PlayerSession` exposes the player's `ModuleInfo` to views, polls `player.state` once per display frame, and republishes order/pattern/row and per-channel instrument only when they change; the full `PlaybackState` is kept unobserved in `playbackState` for per-frame drawing.

`Shared/Queue/QueuePlayer.swift` sits above that: it owns the session, the `PlaylistStore` and the `PlayOrder`, and the toolbar, menus, media keys and Dock menu all call it. It moves to the next song on the player's `.ended` event, not on a display-link tick, so it works with the window closed. `AudioEngine` is paused whenever nothing is playing; a seek while paused starts it briefly, because `Player` commands only apply while audio is being pulled.

### UI
- **SwiftUI** throughout; precise per-frame drawing is a `CanvasDrawing` object in `Shared/`, put on screen by each platform's `CanvasView` (an `NSView` or `UIView` with a display link)
- **`@Observable`** for live playback state
- **SwiftData** for persistence (queue, playlists, per-file settings)
- `NavigationSplitView`: left sidebar (playlist), main content (pattern view), right inspector (sample list)
- Bottom strip: stereo visualization

### Audio Threading
- Audio render block runs on a real-time CoreAudio thread — never block it, never allocate on it, never touch it from UI
- UI polls once per frame via `CADisplayLink`. On macOS, obtain it via `NSScreen.displayLink(target:selector:)` (or `NSView.displayLink(target:selector:)`) — the `CADisplayLink(target:selector:)` initializer is iOS-only.
- Types that own the render block are `nonisolated final class: @unchecked Sendable` so Swift 6 doesn't infer main-actor isolation for the render closure

### Data Model and Persistence
- **`TrackerFile`**: `contentHash` (MD5, stable identity), `displayName`, `moduleTitle`, optional per-song loop settings, stereo separation and volume adjustment, measured loudness — synced store
- **`TrackerFileLocal`**: keyed by `contentHash`; security-scoped `bookmarkData`, last-played subsong/order/row — local store
- **`Playlist`** / **`PlaylistEntry`**: a playlist as last saved, ordered via explicit `position: Int`; the unnamed one is the queue
- **`PlaylistDraft`**: a named playlist's unsaved changes — local store. Views use `SongList`, not these models
- **Two-store split**: separate `ModelConfiguration` for synced and local-only data (see `Shared/Persistence/AppSchema.swift`)
- **No migrations until 1.0 is tagged.** Change models freely: no `VersionedSchema`, no migration plan, no tests of old libraries. If a library can't be opened, the app puts it aside, starts a new one and only logs it (`AppSchema.swift`). Keep that working: it must never crash at launch or delete the old one
- Syncing is through the files in the songs folder, not the database: see `docs/library-folder.md`

### Pattern View
- Cell format: `C-3 01 1F3` (note / sample / effect) in monospace; note, sample, effect in distinct colors
- Playhead fixed near the top; rows scroll upward (future rows come from below)
- Order boundaries: thin divider row (visual only, no temporal space)
- Many-channel modules (XM/IT, 32–64 channels): the horizontal timeline layout (`Shared/PatternView/TimelinePatternView.swift`, DESIGN.md "Timeline layout")

### Visualizations
- Drawn per frame from `PlaybackState` (VU, voice state) and the stereo output
- **MVP**: small oscilloscope per channel (in channel headers) + stereo oscilloscope in bottom strip
- **Later**: per-sample waveform with playhead, spectrum analyzer, lissajous/vectorscope

## Testing

- Use **Swift Testing** (`import Testing`, `@Test`, `#expect`) — not XCTest.
- Run tests with `Cmd+U` in Xcode, or `xcodebuild -project Sequence93.xcodeproj -scheme Sequence93 -destination 'platform=macOS' test`. For iOS, use the `Sequence93 iOS` scheme and a simulator.
- Use `@testable import Sequence93` to access internal types from tests.
- **What to test**: pure logic — SwiftData model behavior, file-loading integration, playback coordination code in the app layer.
- **What not to test**: SwiftUI views; audio rendering and format parsing (libopenmpt's job, and OpenMPTKit tests its own binding).
- **Test files**: don't commit third-party module files — most scene MODs have no license and this repo is public. Generate fixtures in code (see OpenMPTKit's `Tests/OpenMPTKitTests/Fixtures.swift`) or use the BSD-licensed modules vendored with libopenmpt.
- `Sequence93UITests` exists but is low priority — skip it until the UI is stable. The scheme leaves it out of test runs.
- Force-unwrapping (`!`) is acceptable in test code where a crash is a valid failure signal.

## Coding Standards

### Swift Style

- `let` over `var`; structs over classes for data types
- Enums with associated values over integer-coded data
- `Sendable` on all types crossing thread boundaries
- No force-unwrapping except in tests
- No premature abstraction — two concrete uses before extracting a helper
- Swift 6 language mode, strict concurrency, warnings as errors
- Prefer `@Observable` over `ObservableObject`
- Use `async/await` for all async operations
- Follow Apple's Swift API Design Guidelines
- Use `guard` for early exits

### SwiftUI Patterns

- Extract views when they exceed 100 lines
- Use `@State` for local view state only
- Use `@Environment` for dependency injection
- Prefer `NavigationStack` over deprecated `NavigationView`
- Use `@Bindable` for bindings to @Observable objects

### Error Handling

Don't show error messages for expected states, such as a first launch with no library, a library from an older version, or an empty folder. Alerts are for something the user asked for that failed, or that they have to act on.

Use typed errors conforming to `LocalizedError`:

```swift
enum AppError: LocalizedError {
    case loadFailed(url: URL, underlying: Error)
    case validationError(message: String)

    var errorDescription: String? {
        switch self {
        case .loadFailed(let url, let error): return "\(url.lastPathComponent): \(error.localizedDescription)"
        case .validationError(let msg): return msg
        }
    }
}
```

## DO NOT

- Write UITests during scaffolding phase
- Use deprecated APIs (UIKit when SwiftUI suffices)
- Create massive monolithic views
- Use force unwrapping (`!`) without justification
- Ignore Swift 6 concurrency warnings
- Commit module files you don't have the rights to redistribute

## File Access

Use `NSOpenPanel` and security-scoped bookmarks from day one to keep Mac App Store submission viable (even though initial distribution is direct download).

## Distribution

- macOS: direct download (notarized), not Mac App Store initially — but keep the door open via security-scoped bookmarks
- iOS/iPadOS: App Store (phase 2)
