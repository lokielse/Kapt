# Kapt MVP: design

Status: draft for approval · Date: 2026-12-18

## 1. Intent

Kap (wulkano/Kap) is unmaintained: last release 3.6.0 in 2022, Electron 13, and broken on recent macOS.
Kapt is a native macOS replacement that keeps Kap's core loop:

**select an area → record → trim → export a small, sharp GIF or video.**

The owner picked Kap over alternatives because its exports are **small and sharp**. That property
is the product. Everything else is in service of a fast, reliable version of Kap's loop.

### What Kap users actually complain about (wulkano/Kap issues, sorted by reactions)

| Rank | Issue | Kapt answer |
|---|---|---|
| 80 👍 | #1059 Recording error · 28 👍 #921 can't start within 5 s | Native ScreenCaptureKit, no helper process, explicit errors |
| 61 👍 | #1125 10 s to show the selection overlay · 45 👍 #1088 UI after 3 s | Overlay panels created once and reused; budget < 150 ms |
| 58 👍 | #1063 broken on latest macOS | Native and current-OS only (macOS 26+) |
| 38 👍 | #145 record computer audio | ScreenCaptureKit system audio |
| 24 👍 | #150 custom shortcuts · 8 👍 #653 start/stop hotkey | Global start/stop shortcut |
| 18 👍 | #14 export as GIF · 11 👍 #117 lossy GIF · 6 👍 #1043 / 2 👍 #1072 GIF quality | gifski |
| 15 👍 | #129 pause recording | Pause/resume |
| 13 👍 | #115 trim after capture | Editor with trim |

## 2. Goals, non-goals, anti-goals

**Goals (MVP)**

1. A menu bar app. Clicking the icon opens the selection overlay. While recording, the icon shows
   the elapsed time; clicking it stops. Pause/resume is in the menu.
2. A selection overlay on every display. Drag to draw a rectangle; move and resize it with handles;
   hover a window and click to snap to it; select a full screen with one action; type width and
   height; Esc cancels. The last selection is remembered.
3. Recording at 30 or 60 fps from the selected rectangle, at native pixel resolution (Retina 2×).
   Options: show pointer, highlight clicks, microphone (choose the device), system audio.
   Kapt's own windows are excluded from the capture.
4. An editor window: preview, trim start and end, pick a format (GIF, MP4 H.264, MP4 HEVC),
   pick fps and output size (with aspect ratio locked), mute, and see an estimated file size.
5. Export with progress and cancel. Afterwards: copy to the clipboard, save to a folder,
   reveal in Finder, or drag the file out of the window.
6. Permission onboarding for Screen Recording and Microphone, with a deep link to System Settings.
7. A global start/stop shortcut, user-configurable.
8. Settings: default save folder, fps, pointer/click/audio defaults, GIF looping, shortcut, launch at login.

**Non-goals (MVP)**: WebM, AV1, and APNG export; Kap plugin compatibility; a plugin system;
upload or share services; webcam overlay; editing beyond trim; recording history;
Windows or Linux; Mac App Store; Intel Macs.

**Anti-goals** (failure even if everything technically works):

- Exports larger or blurrier than Kap's for the same clip.
- A selection overlay that appears noticeably late, or a recording that fails to start silently.
- Requiring the user to install anything (ffmpeg, etc.).

## 3. Constraints and decisions already made

| Decision | Value | Why |
|---|---|---|
| Minimum OS | **macOS 26** | Owner's choice. Covers ~78% of Homebrew macOS installs (90 days to 2026-12-18); the remaining users are mostly on 15 |
| CPU | **Apple Silicon only** (arm64) | macOS 27 already dropped Intel, and VideoToolbox constant-quality H.264 (the export path below) is an Apple Silicon feature. *Builder's call, owner may override* |
| Language/UI | Swift 6 (strict concurrency), SwiftUI + AppKit where needed | Context doc |
| Distribution | GitHub Releases + Sparkle + Homebrew cask, **not sandboxed**, Developer ID + notarized | Owner's choice |
| License | **MIT** for Kapt | Same as Kap |
| WebM/AV1 | Not in MVP | Weak demand: WebM #86/#90 have 2–3 👍; the AV1 issues have 0 👍 and complain about speed (#1000, #984). macOS can't encode AV1 |
| GIF | Yes, via a bundled **gifski** CLI (AGPL-3.0) run as a subprocess | Smaller than Kap's pipeline at equal quality (see research). Shipped as a separate executable with its license and source link, not linked, so Kapt stays MIT. Its author also offers alternative licensing |
| Bundle ID | **`dev.soo.kapt`** (log subsystem the same) | Owner's domain soo.dev. All lowercase: bundle IDs match case-insensitively in most places, but `defaults`, `tccutil reset ScreenCapture <id>`, and log filters are typed by hand, so one canonical spelling avoids mismatches |
| No ffmpeg in the app | — | Native encoders reach the size goal (see §5) |

## 4. Approaches considered

| | Approach | Trade-off |
|---|---|---|
| A | `SCRecordingOutput` (direct-to-file) + `AVAssetExportSession` | Least code, but there is no control over the recording bitrate, and export presets came out **5–10× larger** than the tuned path in the benchmark. Fails the core goal |
| **B (chosen)** | `SCStream` → own `AVAssetWriter` for the recording; `AVAssetReader` → `AVAssetWriter` with tuned VideoToolbox settings for export; gifski for GIF | Full control over both encodes, so the size/sharpness goal is met; pause is just dropping buffers and shifting timestamps. ~2× the capture code of A, and audio/video timing is ours to handle (SCK puts all buffers on one clock, which keeps it manageable) |
| C | Depend on wulkano/Aperture | Another half-maintained dependency; targets older macOS; no control over the export |

**Chosen: B.** Decided by Claude after the owner delegated "the how" with the size/sharpness goal.
Evidence: `docs/research/2026-12-18-encoder-benchmark.md`.

## 5. Encoding design (the core of the product)

### 5.1 Recording (intermediate file)

- `SCStream` with `SCContentFilter(display:excludingApplications:[Kapt])`. `sourceRect` is the
  selection in display points; `width`/`height` are the selection size × `backingScaleFactor`.
  `minimumFrameInterval` = 1/fps; `showsCursor` and `showMouseClicks` come from the options;
  `capturesAudio` is for system audio; `captureMicrophone` + `microphoneCaptureDeviceID` are for the mic;
  `queueDepth` is 8.
- The writer saves to `~/Library/Caches/Kapt/Recordings/<uuid>.mov`:
  - Video: HEVC via VideoToolbox, `Quality = 0.9` (visually lossless working copy), keyframe
    every 1 s so scrubbing in the editor is instant. A recording is re-encoded once on export, so
    the intermediate must be high quality (Kap issue #493: GIFs transcoded from lossy sources).
  - Audio: system audio and microphone go to **two separate AAC tracks** (no mixing at record time).
    Export mixes them (or drops them when muted).
  - Only frames with `SCFrameStatus.complete` are written. Idle frames are skipped, so static
    screens cost almost nothing.
- **Pause**: while paused, drop incoming buffers. On resume, accumulate the paused duration and
  subtract it from every later presentation timestamp (video and audio alike).
- Start must succeed or fail with a clear error within 2 s. Never hang (Kap #921).

### 5.2 Video export (MP4 H.264 / MP4 HEVC)

`AVAssetReader` (time range = trim) → optional scale/fps conversion → `AVAssetWriter`:

| Setting | H.264 (default) | HEVC |
|---|---|---|
| Codec | `AVVideoCodecType.h264`, High profile | `.hevc`, Main, `hvc1` tag |
| Rate control | `kVTCompressionPropertyKey_Quality` = **0.70** (no bitrate target) | 0.70 |
| Frame reordering (B-frames) | **off** (`AVVideoAllowFrameReorderingKey: false`) | off |
| Max keyframe interval | **10 s** (`fps × 10` frames, and `MaxKeyFrameIntervalDuration` = 10) | same |
| Pixel format/colour | 4:2:0, BT.709 tagged | same |
| Dimensions | rounded to even | same |
| Audio | AAC 128 kbps stereo; system + mic mixed via `AVAudioMix`, or no track if muted | same |

- **B-frames off is critical.** With AVAssetWriter's default (reordering on), the scroll clip came out
  2.4× larger at the same Quality. With it off, AVAssetWriter reproduces the ffmpeg-VideoToolbox numbers
  (verified 2026-12-18; see research doc). `AVVideoQualityKey` is honoured for H.264/HEVC even though
  the header comment says JPEG/HEIC only.
- fps reduction: drop frames by timestamp (keep the first frame of each 1/fps slot). The output stays
  variable-frame-rate like the source; MP4 handles that natively.
- Scaling: `VTPixelTransferSession` (hardware, Lanczos-class quality).
- **Acceptance bar**: on the benchmark clips *and* at least three real recordings (Retina; one with
  a gradient or video in the frame), the default H.264 export must be **≤ Kap's size**
  (libx264 CRF 23) with **VMAF ≥ Kap − 1.5**. If the bar is missed, tune Quality and GOP before
  anything else. Keep `scripts/bench/` up to date for this.

### 5.3 GIF export

- `AVAssetReader` decodes the trimmed range at the target fps and size into 8-bit YUV 4:2:0 frames.
  A pure-Swift `Y4MWriter` streams them into `gifski --fps N --width W --height H --quality Q
  [--lossy-quality L] [--repeat -1] -o out.gif -` over a pipe.
- The intermediate is variable-frame-rate (idle frames are skipped), but y4m is constant-rate. The
  frame feeder must **sample-and-hold**: for every output slot `k/fps`, emit the latest source frame
  with PTS ≤ that time. Otherwise static stretches would collapse and the GIF would play too fast.
  gifski deduplicates identical consecutive frames itself, so this costs no file size.
- Colour: read frames as 8-bit 4:2:0 video-range, BT.709 (reader output settings), split the CbCr plane
  into planar U and V, and write the header `YUV4MPEG2 W<w> H<h> F<fps>:1 Ip A1:1 C420jpeg XCOLORRANGE=LIMITED`.
  Always pass `--y4m-color-override bt709`, because gifski otherwise assumes BT.601 for sizes ≤ 720×480
  (`src/bin/y4m_source.rs`). Keep a colour-patch round-trip test (mean ΔRGB ≤ 6).
- Progress = frames written / total frames. Cancel = terminate the process and delete the partial file.
- Defaults: 15 fps, 1× point size (half the Retina pixels), quality 90, loop forever. The editor
  lets the user change fps/size and offers a "Smaller file" toggle (`--quality 80 --lossy-quality 70`).
- gifski (an unmodified crates.io release with default features, so **no** embedded ffmpeg) is built for arm64
  **only by a CI workflow** (`.github/workflows/gifski.yml`). The workflow publishes it as a `gifski-<version>`
  prerelease asset on this repo. `scripts/fetch-gifski.sh` downloads it and checks it against the SHA-256 in
  `scripts/gifski.lock`, so dev machines need no Rust toolchain. (The official prebuilt binary was rejected:
  it statically embeds ffmpeg and is 20 MB for arm64.)
  The binary goes in `Kapt.app/Contents/Helpers/gifski`, signed with the hardened runtime, and is **not committed**.
  Its LICENSE is shipped in `Contents/Resources/Licenses/` and shown in About → Acknowledgements.

### 5.4 Size estimate in the editor

Run the real export on a 2 s sample (from the middle of the trimmed range) in the background,
debounced 500 ms after an option changes, then extrapolate linearly. Show it as "≈ 1.2 MB".

## 6. App architecture

```
Kapt/
├─ project.yml                 # XcodeGen spec → Kapt.xcodeproj (generated, git-ignored)
├─ App/                        # app target: UI and glue only
│  ├─ KaptApp.swift            # @main, NSApplicationDelegateAdaptor, Settings scene
│  ├─ MenuBar/                 # NSStatusItem controller (click = select; timer while recording)
│  ├─ Selection/               # SelectionOverlayController, one NSPanel per NSScreen + SwiftUI view
│  ├─ Editor/                  # EditorWindow: AVPlayerLayer + custom Kap-style trim bar + options bar
│  ├─ Export/                  # ExportWindow: progress, cancel, post-export actions, drag-out
│  ├─ Onboarding/              # permission flow
│  ├─ Settings/
│  └─ Resources/               # Assets, Info.plist, entitlements, Licenses/
├─ Packages/KaptCore/          # SwiftPM, no AppKit UI; unit-tested with `swift test`
│  ├─ Sources/KaptCore/
│  │  ├─ Geometry/             # AppKit global coords ↔ SCK display coords, even-rounding, aspect fit
│  │  ├─ Capture/              # ShareableContent, Recorder (SCStream + AVAssetWriter), RecordingOptions
│  │  ├─ Export/               # ExportOptions, VideoExporter, GIFExporter, Y4MWriter, SizeEstimator
│  │  └─ Session/              # RecordingSession state machine
│  └─ Tests/KaptCoreTests/
├─ scripts/
│  ├─ fetch-gifski.sh          # + gifski.lock; the binary is built by CI
│  └─ bench/                   # encoder benchmark (dev-only; ffmpeg not shipped)
└─ docs/
```

Dependencies (SwiftPM): `sindresorhus/KeyboardShortcuts`, `sindresorhus/LaunchAtLogin-Modern`.
Sparkle is added in the release milestone. Settings storage: `@AppStorage`.

### 6.1 Session state machine (`KaptCore/Session`)

```
idle ──select──▶ selecting ──confirm──▶ starting ──ok──▶ recording ⇄ paused
  ▲                 │ esc                  │ error            │ stop
  └─────────────────┴──────────────────────┴──── (alert) ◀───▶ finishing ──▶ editing ──▶ exporting ──▶ done
```

- One session at a time.
- The global shortcut is: idle → selecting; selecting → start; recording/paused → stop.
- Pure Swift with injected side effects, so it is unit-testable.

### 6.2 Selection overlay

- One borderless, non-activating `NSPanel` per screen: `level = .screenSaver`,
  `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`, clear background, SwiftUI content.
- **Panels are created at launch and on `didChangeScreenParametersNotification`, then shown and hidden.**
  This is what keeps the overlay under the 150 ms budget (Kap #1125).
- The selection belongs to one display. Dragging across displays clamps to the display where the
  drag started (same as Kap).
- Window snapping: on overlay show, fetch `SCShareableContent` windows (on-screen, layer 0,
  not Kapt) asynchronously. Hover highlights the frontmost window under the pointer; click
  selects its frame clipped to the display.
- Controls: a floating bar under the selection with W×H fields, an aspect lock, fps,
  pointer/clicks/mic/system-audio toggles, Record. Enter = Record; Esc = cancel.
- Coordinates: AppKit global (origin at the bottom-left of the primary screen) → SCK `sourceRect`
  (display-local points, origin at the top-left): `y = displayFrame.maxY - rect.maxY`.
  This lives in `Geometry` with unit tests for multiple displays at different scales.

### 6.3 Recording indicator

The status item shows a red dot and `mm:ss`. Clicking it stops. Its menu has Pause/Resume and Cancel.
A thin border is drawn around the recorded area on screen and excluded from the capture.

### 6.4 Post-export actions

- **Copy**: write the file URL to the pasteboard; for GIF, also write `com.compuserve.gif` data,
  so it pastes as an animation into Slack and others (Kap #725).
- **Save**: to the default folder (setting, `~/Desktop` by default) as `Kapt <date> at <time>.<ext>`.
- **Reveal in Finder**.
- **Drag-out**: the export window shows a thumbnail that is an `NSItemProvider` file drag source.
- After an export, the intermediate recording is kept until the editor window closes, then deleted.

### 6.5 UI/UX: Kap parity, refined

The owner's direction: **keep the UI and UX basically the same as Kap, keep it refined, and improve where we can.**
The values below come from Kap's source (`renderer/components/**`, `renderer/containers/**`, `renderer/utils/inputs.js`).
"Kap" rows are parity requirements. "Kapt+" rows are improvements. All sizes are in points.

**Selection overlay**

| | Behaviour |
|---|---|
| Kap | Before anything is drawn, the whole screen is dimmed `black @ 0.5` with a crosshair cursor. After drawing, only the area outside the selection stays dimmed. During recording the dim drops to `@ 0.1`. Dim changes animate 0.5 s ease-in-out |
| Kap | Selection border: 1 px white outline plus a 1 px dashed black line on top, so it reads on any background |
| Kap | Eight handles: 8 pt white circles with a 1 pt grey border, centred on the corners and edge midpoints. Cursors are ns/ew/nwse/nesw-resize; it is the move cursor inside the selection. Edge handles are hidden when the ratio is locked. All handles are hidden while recording |
| Kap | While drawing or resizing, a W and H label (two lines, ~10 pt, 1 px white text shadow) follows the pointer at a 10 pt offset. It flips to the other side within 40 pt of the right edge and 35 pt of the bottom edge |
| Kap | The minimum selection is 20 × 20. Holding **Shift** while resizing temporarily locks the ratio; **Option** resizes from the centre; **Esc** closes the overlay; a click-drag outside the selection starts a new one |
| Kapt+ | Hover highlights the window under the pointer (a 2 pt system-accent border plus the app name and size); click selects that window. Kap only offered this through a menu |
| Kapt+ | Arrow keys nudge the selection by 1 pt (Shift = 10 pt); Return starts recording |
| Kapt+ | Edges snap within 6 pt to window edges and to the display's centre lines, with a subtle guide line. Hold ⌘ to disable snapping |

**Action bar** (floating, under the selection)

| | Behaviour |
|---|---|
| Kap | 464 × 64. By default it is horizontally centred at 80% of the screen height. It can be dragged anywhere on the display, and its position and the ratio-lock state are remembered. It fades out (0.2 s) while a selection is being drawn, moved, or resized |
| Kap | **Main mode**, left to right: Crop icon (switches to advanced mode) · Applications menu (window list to snap to) · **Record button** · Fullscreen toggle · More (cog) menu |
| Kap | **Advanced mode** (0.2 s cross-fade with main mode): aspect ratio pop-up (`16:9, 5:4, 5:3, 4:3, 3:2, 1:1`, plus `Custom n:m` showing the current simplified ratio) · ratio-lock link toggle · W field · swap button · H field. Fields clamp to 20…screen size; out-of-range input shakes the field and is corrected |
| Kap | Record button: a 48 pt ring with a 2 pt border and a 24 pt red inner dot. Until a selection exists it is a hollow ring. When the mic is enabled, two ripple rings pulse (1.8 s, scale 1 → 1.3, fading out, the second offset by 0.9 s) while the input level is above the threshold |
| Kap | Cog menu: About Kapt · Settings… · Microphone ▸ (None, then the devices) · Quit |
| Kapt+ | The bar is an `NSVisualEffectView` (`.hudWindow` material) with a 12 pt corner radius and a soft shadow, instead of Kap's flat 4 pt box. Icons are SF Symbols with tooltips and VoiceOver labels; full keyboard focus is supported |
| Kapt+ | The cog menu adds **System Audio**, **Show Pointer**, **Highlight Clicks**, and **Frame Rate ▸ 30/60** as checkable items, so recording options never need the Settings window |

**Recording**

| | Behaviour |
|---|---|
| Kap | The overlay stays up and dims to `@ 0.1`; the area being recorded is visible. Clicking the menu bar icon stops recording |
| Kapt+ | The overlay ignores mouse events while recording. The status item shows a stop glyph plus `m:ss`; its menu has Pause/Resume and Cancel. Reduce Motion is respected for every animation |

**Editor window**

| | Behaviour |
|---|---|
| Kap | Dark window (`#222222` with window vibrancy), hidden title bar with traffic lights, the video filling the window at its aspect ratio. Minimum 360 × 392; the initial size fits the video |
| Kap | Hovering the video reveals the bottom controls: play/pause on the left, then current time and duration, then the trim bar, then mute on the right |
| Kap | Trim bar: a 4 pt track `white @ 0.2`, 4 pt radius. The selected range is filled with a gradient `#9300ff → #5272e2 → #05e6b5`. There are two white 5 × 16 trim handles with a 2 pt radius. Hovering shows a 132 × 88 thumbnail preview with a time label. Clicking inside the range seeks |
| Kap | Options bar under the video (24 pt controls, `white @ 0.1` fills): left side **Size** (W × H fields, linked, plus a presets menu showing `W x H (N%)`) and **FPS** pop-up; right side **Format** pop-up, **Destination** pop-up, and an **Export** button |
| Kapt+ | Formats: `GIF`, `MP4 (H.264)`, `MP4 (HEVC)`. Destinations: `Save to Disk` (default) and `Copy to Clipboard`. A live **estimated size** (`≈ 1.2 MB`, §5.4) sits next to Export. For GIF there is a **Smaller file** toggle |
| Kapt+ | Keyboard: Space plays/pauses; I and O set the trim in and out points at the playhead; ⌘E exports; ← and → step one frame |

**Export** (inside the editor window, as Kap does in its conversion view)

| | Behaviour |
|---|---|
| Kap | During conversion, the editor switches to a preview with a progress bar and a title bar with Cancel. When it is done, the title bar offers **Copy** and **Show in Finder** |
| Kapt+ | The finished-state thumbnail is draggable into any app. Failures show the cause and a **Retry** button. Kap's separate Exports history window is out of scope for the MVP |

**Global look**: follow the system appearance (light and dark); use the system accent colour for focus and selection; SF Pro / SF Mono for numbers in fields; Kap blue `#007aff` only where Kap used it on brand surfaces (the app icon and onboarding).

## 7. Errors and permissions

- On first selection, `CGPreflightScreenCaptureAccess()` is checked. If access is missing, show
  onboarding: why it's needed, an "Open System Settings" button (deep link to Privacy → Screen
  Recording), and a note that macOS may require relaunching Kapt.
- The microphone is requested only when the user enables it.
- Errors are user-facing alerts with a one-line cause and an action (retry, open settings).
  Never just log and carry on.
- Dev signing: ad-hoc builds lose the Screen Recording grant on every rebuild.
  The README explains signing debug builds with a stable Apple Development identity.

## 8. Testing

- **Unit (KaptCore, `swift test`)**: Geometry conversions; `Y4MWriter` byte layout; even-rounding
  and aspect math; the state machine; the export-settings builder (asserts the exact VT keys and values);
  the fps-drop selector; timestamp shifting for pause.
- **Integration (KaptCore)**: synthesize a short clip with `AVAssetWriter` from generated frames,
  then run `VideoExporter` and `GIFExporter` (gifski from `PATH` in tests) and assert dimensions,
  duration (±1 frame), frame count, and that cancel leaves no file.
- **Manual checklist** (documented in `docs/testing.md`): multi-display selection, window snap,
  Retina vs non-Retina, mic + system audio sync, pause/resume, permission flow on a fresh user.
- **Benchmark**: §5.2 acceptance bar, re-run before each release.

## 9. Milestones

1. **Skeleton**: XcodeGen project, KaptCore package, menu bar icon, CI (build + `swift test`).
2. **Capture**: Geometry, Recorder (video only, then audio, then pause), state machine;
   a full-screen recording works end-to-end into a `.mov`.
3. **Selection overlay**: drag/resize/window snap/controls bar.
4. **Export**: VideoExporter + benchmark acceptance on real recordings; CI-built gifski + GIFExporter.
5. **Editor + export window**: trim, options, size estimate, post-export actions.
6. **Polish**: onboarding, settings, global shortcut, launch at login.
7. **Release** (after MVP): Developer ID signing, notarization, Sparkle, Homebrew cask, GitHub Actions release.

## 10. Calls made by Claude (owner may override)

- Apple Silicon only.
- Formats in MVP: GIF, MP4 H.264 (default), MP4 HEVC. APNG deferred (9 Kap issues, large files).
- System audio included in MVP (the 38 👍 request is cheap with SCK).
- Video exports default to the full recorded (Retina) resolution, for sharpness. GIF defaults to 1×
  at 15 fps, because GIF size grows with pixels × fps.
- Repo layout as in §6.

## 11. Left to the builder

Exact SwiftUI layout and visuals of the overlay, editor, and export window (follow Kap's interaction
model, use native controls); the gifski release tag to pin; CI provider details (GitHub Actions on a
macOS 26 runner); log subsystem naming.
