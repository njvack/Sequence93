# Vendored libopenmpt — Notes & Ideas

A reality-check / design-notes file for the option of using libopenmpt as the
actual playback engine for SwiftMod-the-app, while keeping SwiftModCore as the
hand-rolled "learn how trackers work" project.

## Why consider this at all

Building a tracker player that "plays most stuff well" across MOD / S3M / XM /
IT / FC4 / etc. is a multi-year solo project. The format parsing is the easy
20%; the long tail is:

- Mixer quality (interpolation, anti-click, volume ramping).
- Bug-for-bug tracker quirks. ProTracker alone has dozens of "this effect
  behaves differently on tick 0 vs. with no parameter vs. chained with that
  other effect" cases that real modules in the wild depend on.
- IT's own complexity: NNAs, envelopes, resonant filters, instrument vs.
  sample mode, compressed samples.
- FC4 is a whole separate engine, not in the MOD lineage at all.

libopenmpt is the OpenMPT playback engine extracted as a library, BSD-licensed,
plays essentially everything (MOD / S3M / XM / IT / MTM / FC and ~30 more),
and has decades of quirk-fixing against a huge corpus. It is what Cog, VLC's
module plugin, and most modern serious players use.

Alternatives ranked:

1. **libopenmpt** — best correctness, most active development.
2. **libxmp** — lighter, broad format support, slightly less obsessive about
   ProTracker bug-compatibility.
3. **libmikmod** — long lineage, slow development, playback accuracy behind
   libopenmpt.
4. **libmodplug** — ancestor of libopenmpt, essentially unmaintained, known
   bugs that openmpt has fixed.

## C++ vs Swift interop concern

libopenmpt is mostly C++ internally, but ships a **C API** (`libopenmpt.h`)
specifically so callers like Swift can use it. The C++ is invisible to you;
from Swift's perspective it's a C library. The only wrinkle is linking the
C++ runtime — on Apple platforms that's `linkerSettings: [.linkedLibrary("c++")]`
on the system library target. Trivial.

## OpenMPTSwift (third-party wrapper)

<https://github.com/lukasz-pomianek/OpenMPTSwift> exists and provides:

- Pre-built `libopenmpt.xcframework` + Swift wrappers.
- `OpenMPTPlayer` (high-level AVAudioEngine-backed playback) and
  `OpenMPTModule` (low-level "render N frames").
- iOS 17+ / macOS 15+ / Swift 6.

Caveats:

- 2 stars, single author, very new. No `LICENSE` file at the repo root
  (README claims BSD).
- Platform floor is aggressive.
- The wrapper itself is small — basically an afternoon to write yourself.

Realistic options ranked:

1. Use it as a quick proof-of-concept.
2. Vendor the idea, not the package — fork or rewrite a thin wrapper against
   libopenmpt directly. Keep the Swift API matching SwiftModCore idioms
   (Sendable types, `let`-heavy structs, etc).
3. Hybrid: SwiftModCore stays the from-scratch MOD engine for the fun of it,
   libopenmpt (via your own wrapper) for everything else in the actual app.

## Vendoring approaches

Three flavors, with different tradeoffs:

### 1. Pre-built xcframework (what OpenMPTSwift does)

- Drop `libopenmpt.xcframework` into the repo, or host it and reference by
  URL+checksum in `Package.swift` as a `.binaryTarget`.
- Pros: fast builds, no C++ toolchain dance, simple Package.swift.
- Cons: binary in repo (or hosting story), manual rebuild on libopenmpt
  releases, opaque (can't patch or step into it).
- Size: ~2–4 MB per slice, ~10 MB xcframework total.

### 2. Vendor source (libopenmpt's amalgamated source distribution)

- libopenmpt publishes a "small" pre-amalgamated source drop designed for
  exactly this. Drop the `.cpp` files into a SwiftPM C++ target, let SwiftPM
  compile it.
- Pros: builds from source as part of the project, easy to update (replace
  tarball), no binaries in git, debuggable.
- Cons: longer clean builds, requires `cxxSettings` and `linkerSettings`,
  may need `#define` flags to disable unused formats/features.
- **This is probably the right path** for a project like SwiftMod: in-tree,
  no hosting, updates are "rm -rf vendor/libopenmpt && drop in new tarball."

Likely shape:

```
src/SwiftMod/
  Sources/
    Clibopenmpt/              ← vendored C++ source + module.modulemap
      include/libopenmpt/libopenmpt.h
      src/*.cpp               (or the amalgamated all.cpp)
    SwiftModOpenMPT/          ← Swift wrapper, imports Clibopenmpt
    SwiftModCore/             ← existing hand-rolled engine
    SwiftModFormats/
```

`Clibopenmpt` is a `.target` with `cxxSettings`, `linkerSettings:
[.linkedLibrary("c++")]`, package-level `cxxLanguageStandard: .cxx17`
(libopenmpt needs C++17).

Note: VERSION-stamp the vendor drop somewhere obvious
(`// libopenmpt vX.Y.Z — vendored YYYY-MM-DD` in `module.modulemap` or a
`VENDOR.md`) so future-you knows what's in there.

### 3. SwiftPM system library + Homebrew

- `brew install libopenmpt`, link via a `systemLibrary` target.
- Fine for a CLI on the dev machine; terrible for app distribution. Skip.

## Build caching realities (for option 2)

Happy path: SwiftPM/Xcode does incremental compilation per-file. Once
libopenmpt's `.cpp` files are compiled to `.o` in DerivedData, day-to-day
builds don't recompile them.

Things that trigger a full C++ rebuild:

- Debug ↔ Release switch (separate DerivedData per config; first build of
  each is cold, then cached).
- Clean builds / "Clean Build Folder" / deleting DerivedData.
- Xcode upgrade, Swift version bump, deployment target change.
- New architecture (first arm64-sim build after only building arm64-device).
- CI builds — almost always cold unless DerivedData is explicitly cached.
  ~30–90s for libopenmpt on a typical runner. Noticeable but not catastrophic.
- Changes to `cxxSettings` / compile flags in `Package.swift`.
- `swift package reset` or `Package.resolved` churn.

The xcframework alternative flips this: nothing above triggers a rebuild
(it's already-compiled bits). Cost: manual rebuild when bumping versions.

## libopenmpt C API overview

The C API is deliberately narrow and opaque. You get an `openmpt_module*`
opaque handle and operate on it through ~80 functions. No public access to
internal mixer / sequencer / synthesis state. This is by design — OpenMPT
guards the API surface so they can keep evolving internals without breaking
callers.

### What's accessible

**Module lifecycle**

- `openmpt_module_create_from_memory(data, size, ...)` or stream-based
  `openmpt_module_create(...)`.
- `openmpt_module_destroy(mod)`.
- `_could_open_probability` family — cheap "is this a module?" without
  fully loading.

**Audio rendering**

- Mono / stereo / quad × int16 / float × interleaved / non-interleaved.
  E.g. `openmpt_module_read_float_stereo(mod, samplerate, count, left, right)`.
- Returns frames written; 0 = end of song (unless repeat is set).

**Metadata**

- `openmpt_module_get_metadata(mod, key)` — keys: `title`, `artist`,
  `tracker`, `type`, `type_long`, `originaltype`, `container`,
  `container_long`, `date`, `message`, `message_raw`, `warnings`.
- Dimensional queries: `get_num_channels`, `get_num_patterns`,
  `get_num_orders`, `get_num_instruments`, `get_num_samples`,
  `get_num_subsongs`.
- Named lists: `get_sample_name(i)`, `get_instrument_name(i)`,
  `get_channel_name(i)`, `get_order_name(i)`, `get_pattern_name(i)`,
  `get_subsong_name(i)`.

**Position / seeking**

- `set_position_seconds`, `set_position_order_row(order, row)`, getters.
- `get_duration_seconds`.

**Live playback state**

- `get_current_speed` (ticks/row), `get_current_tempo2` (BPM, double),
  `get_current_order`, `get_current_pattern`, `get_current_row`,
  `get_current_playing_channels`.
- Per-channel VU meters:
  `get_current_channel_vu_mono/left/right/rear_left/rear_right`.

**Pattern data (read-only)**

- `get_pattern_row_channel_command(pat, row, chan, cmd)` — `cmd` selects
  note / instrument / volume-column-effect / volume-column-param /
  effect / param.
- `format_pattern_row_channel_command` — pre-formatted display string.
- `highlight_pattern_row_channel_command` — class info for OpenMPT-style
  syntax coloring.

**Subsongs**

- `select_subsong(i)`, `get_selected_subsong`.
- `set_repeat_count(n)`: -1 = infinite, 0 = play once, n = repeat n times.

### Tuning behavior

Two mechanisms, both narrower than you might hope:

**`set_render_param(param, value)`** — five integer-typed parameters:

- `MASTERGAIN_MILLIBEL` — master gain in millibels (100 = 1 dB).
- `STEREOSEPARATION_PERCENT` — 0 (mono) to 200 (extra wide); MOD-era hard
  panning is 100.
- `INTERPOLATIONFILTER_LENGTH` — 0=default, 1=nearest, 2=linear, 4=cubic,
  8=windowed sinc.
- `VOLUMERAMPING_STRENGTH` — -1=default, 0=off, 1–10 increasing.

**`ctl_set_*` / `ctl_get_*`** — string-keyed back-door settings. Notable:

- `load.skip_samples` (bool) — parse song structure but skip sample data.
  Useful for fast metadata-only scans.
- `load.skip_patterns` (bool) — same for patterns.
- `load.skip_plugins` (bool).
- `load.skip_subsongs_init` (bool).
- `seek.sync_samples` (bool) — replay events on seek to reconstruct sample
  positions / volumes for a clean-sounding seek. Default off.
- `play.at_end` (string) — `"fadeout"` / `"continue"` / `"stop"`.
- `play.tempo_factor` (float), `play.pitch_factor` (float) — independent
  tempo / pitch adjustment.
- `render.resampler.emulate_amiga` (bool) — **the big tracker-accuracy knob.**
  When true, MOD files use a Paula chip filter model instead of the generic
  resampler. Genuinely changes the sound.
- `render.resampler.emulate_amiga_type` (string) — `"a500"` / `"a1200"` /
  `"unfiltered"` / `"auto"`.
- `render.opl.volume_factor` (float) — for OPL-using formats (S3M Adlib,
  some IT).
- `dither` (int) — output dithering when reading int16.

`openmpt_module_get_ctls(mod)` enumerates supported keys at runtime —
canonical way to discover what's available for the linked version.

### What's NOT accessible (matters for SwiftMod's design)

- **No "use ProTracker quirks vs FastTracker quirks" toggle.** libopenmpt
  auto-detects the source tracker from the file and applies the appropriate
  quirk set. Cannot override.
- **No per-channel synthesis state** beyond VU meters and "is playing." No
  current period, current volume, current sample offset, envelope position,
  etc. — exactly the stuff a visualizer would want.
- **No live note injection.** Playback engine, not tracker.
- **No effect-by-effect customization.** Quirks are baked per tracker-version.
- **No DSP insertion points.** Read float samples out; do your own EQ/
  reverb/routing.
- **No write/save.** Read-only.

For "play my collection well," none of this bites — auto-quirks are the
correct behavior. For visualization, the lack of per-channel synthesis
state is the one real wall.

## Patching for synthesis-state inspection

The data is all there internally. `ModChannel` (in `soundlib/Snd_defs.h` /
`soundlib/ModChannel.h`) is the per-channel state struct, with fields like:

- `position` / `position_delta` — current sample position, high-precision
  fixed-point.
- `nPeriod` — current Amiga period.
- `nNote`, `nNewNote`, `nLastNote`.
- `nVolume`, `nRealVolume`, `nGlobalVol`.
- `nPan`, `nRealPan`.
- `pCurrentSample` — pointer to currently playing sample.
- `nInc` — playback frequency increment.
- Envelope positions (volume / pan / pitch) for XM/IT.
- Filter state (IT resonant filter).
- Vibrato / tremolo / panbrello LFO positions.
- Note-off / fade-out state.

It's a plain struct on `CSoundFile`'s channel array
(`m_PlayState.Chn[]`). Not hidden behind obfuscated abstraction.

### Mechanical changes (small)

Three files, roughly:

1. **`libopenmpt/libopenmpt_impl.hpp`** — add C++ methods on `module`:
   ```cpp
   std::int32_t get_channel_current_sample(std::int32_t channel) const;
   double get_channel_sample_position(std::int32_t channel) const;
   std::int32_t get_channel_period(std::int32_t channel) const;
   ```
2. **`libopenmpt/libopenmpt_impl.cpp`** — implement by reaching into
   `m_sndFile->m_PlayState.Chn[channel]`:
   ```cpp
   double module_impl::get_channel_sample_position(std::int32_t channel) const {
       if (channel < 0 || channel >= get_num_channels()) return 0.0;
       const auto& chn = m_sndFile->m_PlayState.Chn[channel];
       return static_cast<double>(chn.position.GetInt()) + chn.position.GetFract();
   }
   ```
3. **`libopenmpt/libopenmpt_c.cpp`** — `extern "C"` shims:
   ```c
   double openmpt_module_get_channel_sample_position(openmpt_module* mod, int32_t channel);
   ```

5–10 lines per accessor across three files. 8–10 useful accessors ≈ an
afternoon.

### Real difficulties

**Thread safety.** Mixer writes `ModChannel` from the audio thread (whichever
thread calls `read_float_stereo`). Reading those fields from the UI thread
mid-render risks torn reads. Three options:

1. **Snapshot inside the render call.** After each `read()`, copy per-channel
   state into a separate struct, push to a lock-free ring buffer or
   atomic-swap pointer. UI thread reads from there. Cleanest design — also
   matches SwiftModCore's "sequencer produces ChannelState, mixer consumes"
   model.
2. **Lock.** libopenmpt doesn't use locks internally; adding one is doable
   but invasive.
3. **Live with tearing.** Fine for VU-meter visuals, less fine for
   sample-position scrubbing.

**Recommend option 1.**

**Sample position semantics.** `ModChannel::position` updates as the mixer
renders, so it represents end-of-last-rendered-buffer, not "right now in your
speakers." Buffer latency between render and playback. Fine for visualization;
for precise A/V sync, track AVAudioEngine buffer scheduling separately.

**Patch maintenance.** Every libopenmpt version bump, re-apply patches.
Two approaches:

- **Patch file:** keep changes as `patches/expose-channel-state.patch`,
  apply during vendor-update script.
- **Fork + rebase:** maintain a public fork, branch from each upstream
  release tag, cherry-pick.

Realistically the internals (`ModChannel`, `m_PlayState`) are *stable* — they
barely change between releases. Maintenance is "every couple years, fix a
rename." Not bad.

**Don't expect upstream to merge.** The OpenMPT team is firm about keeping
the C API narrow and has turned down past requests to expose internal
state. Plan on carrying patches forever, not contributing them.

### Sketch of the new API surface

One snapshot call, fills an array, taken at end of last `read()`. Easy to
consume from Swift, easy to drive a visualizer at frame rate.

```c
typedef struct {
    int32_t  current_sample;        // 0 = no sample playing
    int32_t  current_instrument;
    int32_t  note;                  // last triggered note
    int32_t  period;                // current Amiga period (or equivalent)
    double   sample_position;       // frames into current sample
    double   sample_increment;      // frames per output frame (== pitch)
    float    volume;                // 0.0–1.0, post-envelope, post-globals
    float    panning;               // 0.0 left, 1.0 right
    uint8_t  flags;                 // playing, looping, fading, note-off, etc
} openmpt_channel_state;

void openmpt_module_get_channel_states(openmpt_module*,
                                       openmpt_channel_state* out,
                                       size_t count);
```

## Bottom line

For "play my collection well," libopenmpt is the right answer. The
limitations don't bite — auto-detected quirks are the correct behavior across
thousands of weird old files.

For "I want to visualize sample positions and per-channel pitch," a small
vendored-source fork with snapshot accessors is a weekend of work and gives
correct playback *plus* the visualization hooks. Much cheaper than getting
SwiftModCore to broad-format-parity.

SwiftModCore as a learning project and libopenmpt as the engine are
**complementary, not competing.** What libopenmpt won't show you (per-channel
period, sample position, tick-level state machine) is exactly what
SwiftModCore's `ChannelState`-emitting design *does* expose. Non-overlapping
value.
