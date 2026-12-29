# Style guide

How we write code for Sequence93. Many of the ideas come from [NetNewsWire](https://github.com/Ranchero-Software/NetNewsWire)'s [coding guidelines](https://github.com/Ranchero-Software/NetNewsWire/blob/main/Technotes/CodingGuidelines.md) and Brent Simmons' writing on its architecture.

This file records our choices, not general Swift advice. CLAUDE.md has the hard rules (targets, layout, testing); where the two disagree, CLAUDE.md wins and this file should be fixed. OpenMPTKit has its own guide on the same base; keep the shared parts in step.

## Values

In order:

1. Do not lose data. The queue, play history and file bookmarks are important! Never drop or corrupt them.
2. Don't crash.
3. Audio should not glitch. A dropout is a bug the user hears; treat the render thread as sacred.
4. Be a good platform resident. On the Mac, be a Mac-assed Mac app. On iOS, we should feel at home rather than like a Mac app shoehorned onto iOS.
5. Be fast and frugal with resources. This might run on an M6 Pro. It might run on an old Apple Watch. It should run well in either place.
6. As much as possible, don't have bugs.
7. Make it easy for developers -- and LLMs -- to be productive.

## Approach

- Solve the problem, not less and not more. Don't build for a second case that doesn't exist yet.
- Work at the highest level that does the job: `AVAudioEngine` over Core Audio, SwiftUI controls over hand-drawn ones (unless hand-drawn is more appropriate in a given instance), `NSView` or C only when the higher level can't do it.
- Don't show off. Kindergarten code is good code.

## Swift

- `private` by default; `private(set)` for state others read but don't write.
- Generics only when they remove real duplication or enforce an invariant.
- `precondition` (with a message) for programmer errors that must stop a release build; `assert` for debug-only checks.
- Don't extend Foundation, AppKit or SwiftUI types into our own dialect. An extension on a system type needs several call sites.
- `import AppKit`, not `import Cocoa`.
- Put a `guard`'s `else` body on its own line.
- Four-space indentation.

## Organizing code

- One primary type per file, named for it. Extensions on others' types go in `Type+Topic.swift`.
- In a type: stored properties, then initializers and `deinit`, then API, then overrides.
- After the type: one extension per protocol conformance headed `// MARK: - ProtocolName`, then a `private extension` headed `// MARK: - Private`. Use `// MARK: -` (hyphen) for sections.
- A delegate protocol declared in the same file as its caller comes first.
- Group folders by feature (`PatternView/`), not by kind (`Views/`, `Models/`). Shared code goes in `Shared/`, and platform code in the same feature folder in `Mac/` or `iOS/`.
- Dependencies point down only: libopenmpt → OpenMPTKit → Sequence93. Nothing app-shaped goes in OpenMPTKit. Make a new local package only for a piece with its own reason for being, not to tidy folders.

## Composition

- Every class is `final`. Subclass only where a framework requires it (`NSView`).
- Protocols and delegates for collaboration, each conformance in its own extension. Avoid default implementations in protocol extensions; they become inheritance by another name.
- Several small objects over one large one, but only along a real seam.
- A little repetition beats a clever abstraction.

## Values and copying

- Snapshots and anything that crosses threads are structs with all-`let` fields (`PlaybackState` is the model).
- Small domain values (a note, a cell, an effect) are structs with `let` fields.
- Things with identity and a lifetime (the session, the audio engine, the queue) are classes.
- Building a value in a local `var` before sharing it is fine. Change values you own in place (`mutating`, `inout`) rather than copy-modify-reassign.
- Don't contort code to avoid copies unless Instruments shows a cost. In per-frame drawing, read big collections in place rather than building new arrays.
- SwiftData `@Model` classes stay thin: stored properties and relationships only. Logic goes in plain types that read them.

## Threading

- App code runs on the main actor (the target's default isolation) and stays there.
- Work leaves the main actor only when it can be perfectly isolated (decoding or hashing a file). That stays inside the object doing it: its API is main-actor, `async` where it waits, and callers never see a queue, lock or thread.
- Every actor, detached task or `nonisolated` type needs a reason the main actor can't serve. `nonisolated` only for pure helpers that are actually used off the main actor.
- If the main actor gets blocked, rethink the design rather than spreading concurrency through it.
- Locks, atomics and `@unchecked Sendable` belong only in OpenMPTKit's real-time path. App code uses none of them.

## Observation

- `@Observable` for state the UI shows. Reassign an observed property only when its value changes, so views redraw per row, not per frame.
- Per-frame data (`PlaybackState`, scopes) is pulled on a display-link tick, not observed.
- `NotificationCenter` only for system notifications and rare app-wide broadcasts, posted on the main actor.
- No KVO unless an Apple API requires it. No Combine.

## User interface

- Stock elements first: system controls, toolbars, menus, `NavigationSplitView`, inspectors, standard sheets and alerts. Custom work is the minimum needed.
- SwiftUI for structure and ordinary UI; `NSView` (later `UIView`) where per-frame drawing or scrolling performance matters.
- In hot drawing paths, lay out by hand and build fonts, attributes and measurements once, not on every `draw(_:)`.
- No storyboards or xibs.
- Sizes, colors and type come from `Design/`, not literals in views.
- Every action has a menu item; common ones have keyboard shortcuts. Route them through SwiftUI `Commands` and focused values.
- Respect the accent color, Reduce Motion, Increase Contrast and system font sizes. Custom views get accessibility labels and values.

## Cleanliness

- No `print` in app code. Use `os.Logger` (subsystem and category), at `.debug` unless it's an error.
- Don't commit build products, local settings or scratch files.

## Testing and profiling

- Write tests for lower layers and session logic, and always when fixing a bug. No UI tests for now.
- Passing tests don't prove a bug is fixed. If it needs a manual check, say so in the PR.
- Before a release, run Leaks, Allocations and Audio System Trace against playback to confirm the render thread doesn't allocate or block.

## Version control and docs

- Commit subjects start with an imperative verb ("Add", "Fix").
- Product and architecture decisions go in `DESIGN.md`; smaller worked-through problems go in `docs/notes/`.
