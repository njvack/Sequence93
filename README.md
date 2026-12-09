# Sequence93

A player for tracker music — MOD, S3M, XM, IT and friends from the demoscene era — for macOS, with iOS and iPadOS to follow. Plays through [libopenmpt](https://lib.openmpt.org/) via [OpenMPTKit](https://github.com/njvack/OpenMPTKit), and shows the music the way trackers did: scrolling pattern data, per-channel scopes, sample lists.

Early development. Not yet usable as a daily player.

## Building

Requires macOS 27 and Xcode 27 (Swift 6).

Check out OpenMPTKit next to this repo; the Xcode project references it as a local package at `../OpenMPTKit`:

```
git clone https://github.com/njvack/OpenMPTKit.git
git clone https://github.com/njvack/Sequence93.git
open Sequence93/Sequence93.xcodeproj
```

## Docs

- [`DESIGN.md`](DESIGN.md) — product and architecture design
- [`docs/notes/`](docs/notes/) — design notes on open problems
- [`docs/style-guide.md`](docs/style-guide.md) — coding style, adapted from NetNewsWire
- [`CLAUDE.md`](CLAUDE.md) — conventions for contributors (human or otherwise)
