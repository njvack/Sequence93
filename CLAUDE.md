# Sequence93

A macOS (and eventually iOS/iPadOS) player for tracker module files (MOD, S3M, XM, IT) from the demoscene era. See `DESIGN.md` for the full design document. Targets macOS 27 (and iOS 27 later) minimum, Swift 6 language mode with strict concurrency. No back-compat for older OS versions.

## Project Layout

```
src/Sequence93/           Xcode project root
  Sequence93/             Main app target
  Sequence93Tests/
  Sequence93UITests/
```

## MVP Scope

macOS-only. Key features:
- Drag-and-drop / file picker to load files
- Play, pause, stop, order navigation
- Pattern view with scrolling playhead
- Per-channel oscilloscope visualizations
- Single persistent unnamed queue
- Persistent last-played state

Out of MVP scope: Named playlists, CloudKit sync, other operating systems (iOS, tvOS)

## Architecture

### Module Decoding and Rendering

**libopenmpt** (vendored source) is the playback engine. SwiftMod (the pure-Swift hand-rolled player in this repo) remains as a learning project and reference; it is not used in Sequence93's audio pipeline.

libopenmpt is BSD-licensed, actively maintained, and plays essentially everything — MOD, S3M, XM, IT, MTM, FC and ~30 more formats — with decades of quirk-fixing against a huge corpus. See `VENDORED_LIBOPENMPT_IDEAS.md` for the full rationale and API reference.

**Vendoring strategy**: vendor the amalgamated source distribution (not a pre-built xcframework). Structure:

```
Sequence93.xcodeproj/
  Clibopenmpt/          vendored C++ source + module.modulemap
    include/libopenmpt/libopenmpt.h
    src/*.cpp            (amalgamated source)
  OpenMPTSwift/         Swift wrapper, imports Clibopenmpt
```

`Clibopenmpt` is a target with `cxxSettings`, `linkerSettings: [.linkedLibrary("c++")]`, C++17. Version-stamp the vendor drop in `module.modulemap` or a `VENDOR.md`.

**Swift wrapper** (`OpenMPTSwift`): thin, idiomatic Swift over the C API. `Sendable` types, `let`-heavy structs, `async/await` for loading. Matches SwiftMod idioms so the two layers feel consistent.

**Patching for visualization**: libopenmpt's C API intentionally exposes no per-channel synthesis state (period, sample position, volume, envelope, etc.). We carry a local patch that adds a snapshot API — one call after each `read()` fills an `openmpt_channel_state` array. Three small files change (`libopenmpt_impl.hpp`, `libopenmpt_impl.cpp`, `libopenmpt_c.cpp`). The patch lives in `patches/expose-channel-state.patch`; re-apply on version bumps. See `VENDORED_LIBOPENMPT_IDEAS.md` for the full sketch.

### UI
- **SwiftUI** throughout; `NSViewRepresentable` escape hatches for `Canvas`-based pattern view and visualizations
- **`@Observable`** for live playback state
- **SwiftData** for persistence (queue, playlists, per-file settings)
- `NavigationSplitView`: left sidebar (playlist), main content (pattern view), right inspector (sample list)
- Bottom strip: stereo visualization

### Audio Threading
- Audio render block runs on a real-time CoreAudio thread — never block it, never touch it from UI
- **Triple buffer** (`TripleBuffer.swift` in SwiftMod): lock-free handoff of audio samples from render thread to UI
- **`VisualizationBuffers`**: wraps multiple triple buffers — one per channel plus stereo L/R
- **`CADisplayLink`** (macOS 14+): UI polls visualizations in sync with vsync. On macOS, obtain via `NSScreen.main?.displayLink(target:selector:)` — the `CADisplayLink(target:selector:)` initializer is iOS-only and unavailable on macOS.
- `AudioSession` is `nonisolated final class: @unchecked Sendable` to avoid Swift 6 actor isolation on the render block

### Data Model and Persistence
- **`TrackerFile`**: `contentHash` (SHA-256, stable identity), `bookmark` (security-scoped, device-local), `displayName`, `lastPlayedState`
- **`Playlist`**: ordered list of `TrackerFile` references; MVP = single unnamed instance
- **Two-store split**: separate `ModelConfiguration` for synced data (metadata, playlists) and local-only data (bookmarks, device state) — establish from day one
- **`VersionedSchema` + `SchemaMigrationPlan`** from day one, even before the first migration is needed
- CloudKit sync readiness: all synced properties optional or with defaults; explicit `position: Int` on join models for ordering

### Pattern View
- Implemented as SwiftUI `Canvas` — redraws every `CADisplayLink` tick, needs precise layout control
- Cell format: `C-3 01 1F3` (note / sample / effect) in monospace; note, sample, effect in distinct colors
- Playhead fixed at top; rows scroll upward (future rows come from below)
- Order boundaries: thin divider row (visual only, no temporal space)
- Pre-calculate full order list + total play time at load time by running sequencer without audio

### Visualizations
- All drawn in `Canvas`, fed by `VisualizationBuffers`, updated via `CADisplayLink`
- **MVP**: small oscilloscope per channel (in channel headers) + stereo oscilloscope in bottom strip
- **Later**: per-sample waveform with playhead, spectrum analyzer, lissajous/vectorscope

## Testing

- Use **Swift Testing** (`import Testing`, `@Test`, `#expect`) — not XCTest. The scaffold already uses it.
- Run tests with `Cmd+U` in Xcode.
- Use `@testable import Sequence93` to access internal types from tests.
- **What to test**: pure logic — SwiftData model behavior, file-loading integration, any sequencer/playback coordination code in the app layer.
- **What not to test**: SwiftUI views (too coupled to the rendering pipeline to be worth unit testing); audio rendering (covered by SwiftMod's own tests).
- `Sequence93UITests` exists but is low priority — skip it until the UI is stable.
- Force-unwrapping (`!`) is acceptable in test code where a crash is a valid failure signal.

## Coding Standards

### Swift Style

- `let` over `var`; structs over classes for data types
- Enums with associated values over integer-coded data
- `Sendable` on all types crossing thread boundaries
- No force-unwrapping except in tests
- No premature abstraction — two concrete uses before extracting a helper
- Use Swift 6 strict concurrency
- Prefer `@Observable` over `ObservableObject`
- Use `async/await` for all async operations
- Follow Apple's Swift API Design Guidelines
- Use `guard` for early exits
- Prefer value types (structs) over reference types (classes)

### SwiftUI Patterns

- Extract views when they exceed 100 lines
- Use `@State` for local view state only
- Use `@Environment` for dependency injection
- Prefer `NavigationStack` over deprecated `NavigationView`
- Use `@Bindable` for bindings to @Observable objects

### Error Handling

```swift
// Always use typed errors
enum AppError: LocalizedError {
    case networkError(underlying: Error)
    case validationError(message: String)
    
    var errorDescription: String? {
        switch self {
        case .networkError(let error): return error.localizedDescription
        case .validationError(let msg): return msg
        }
    }
}
```

## Testing Requirements

- Unit tests for all ViewModels
- UI tests for critical user flows
- Use Swift Testing framework (`@Test`, `#expect`)
- Minimum 80% code coverage for business logic

## DO NOT

- Write UITests during scaffolding phase
- Use deprecated APIs (UIKit when SwiftUI suffices)
- Create massive monolithic views
- Use force unwrapping (`!`) without justification
- Ignore Swift 6 concurrency warnings

## File Access

Use `NSOpenPanel` and security-scoped bookmarks from day one to keep Mac App Store submission viable (even though initial distribution is direct download).

## Distribution

- macOS: direct download (notarized), not Mac App Store initially — but keep the door open via security-scoped bookmarks
- iOS/iPadOS: App Store (phase 2)
