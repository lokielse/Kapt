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
| Max keyframe interval | **10 s** (`fps × 10` frames, and `MaxKeyFrameIntervalDuration` = 10) | same |
| Pixel format/colour | 4:2:0, BT.709 tagged | same |
| Dimensions | rounded to even | same |
| Audio | AAC 128 kbps stereo; system + mic mixed via `AVAudioMix`, or no track if muted | same |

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
- Colour: y4m can't carry a BT.709 tag. Verify gifski's YUV→RGB interpretation with a colour-patch
  round-trip test (ΔE < 3). If it is off, feed full-range (`C420jpeg`) frames converted accordingly.
- Progress = frames written / total frames. Cancel = terminate the process and delete the partial file.
- Defaults: 15 fps, 1× point size (half the Retina pixels), quality 90, loop forever. The editor
  lets the user change fps/size and offers a "Smaller file" toggle (`--quality 80 --lossy-quality 70`).
- gifski is built from a pinned release tag for arm64 by `scripts/build-gifski.sh` (cargo).
  The binary goes in `Kapt.app/Contents/Helpers/gifski`, signed with the hardened runtime.
  The binary is **not committed**; the script runs locally and in CI. Its LICENSE is shipped in
  `Contents/Resources/Licenses/` and shown in About → Acknowledgements.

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
│  ├─ Editor/                  # EditorWindow: AVPlayerView (trimming) + options form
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
│  ├─ build-gifski.sh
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
4. **Export**: VideoExporter + benchmark acceptance on real recordings; gifski build script + GIFExporter.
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
