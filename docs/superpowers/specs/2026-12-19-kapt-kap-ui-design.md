# Kapt UI/UX: Kap interaction parity, native look

Date: 2026-12-19. Status: approved approach B (2026-12-19); design awaiting owner approval.
Supersedes §6.2, §6.3 and §6.5 of `2026-12-18-kapt-mvp-design.md` where they disagree. Everything else in
that spec (engine, export, formats, distribution) still holds.

## 1. Intent

Kapt exists so Kap users can switch without relearning anything. Today the app is the Plan 1 dev harness
(`App/DevRecorderController.swift`): clicking the menu bar icon opens a menu, it records the whole main
display, and it exports straight to disk. The owner found three gaps against Kap:

1. Kap opens a selection overlay with a floating toolbar to pick the recording area.
2. Kap's menu bar icon does not open a menu on left click (a menu would show up in the recording).
3. After recording, Kap opens a window with export settings.

**Goal:** the interaction model is one-to-one with Kap — same flow, same layout, same sizes, same
mouse and keyboard behaviour — so a Kap user's muscle memory works unchanged.
**Look:** native macOS 26 controls and materials (owner's choice, option B), following light/dark mode
and the system accent colour, instead of copying Kap's hand-drawn web widgets.

### Non-goals

- Kap's plugin system (share plugins, edit plugins, Plugins preferences tab, `kap-*` npm plugins).
- Analytics, "Send Feedback…", Sentry.
- APNG and WebM formats (decided in the MVP spec).

### Anti-goals (would be a failure even if it works)

- Any menu, window or highlight that appears in the recording.
- Overlay slower to appear than Kap (budget < 150 ms from click to visible; Kap #1125).
- Behaviour that diverges from Kap where a Kap user would notice it (a different click target, a moved
  control, a different default) without a strong reason written down in §8.

## 2. Reference

Values come from wulkano/Kap at `c42692f` (2024-02-14), the last commit:
`main/tray.ts`, `main/windows/{cropper,editor,exports}.ts`, `main/menus/{cog,record,common}.ts`,
`renderer/containers/{cropper,action-bar}.js`, `renderer/components/{action-bar,cropper,editor,exports}/**`,
`renderer/components/preferences/categories/general.js`, `renderer/utils/inputs.js`.
All sizes are points.

## 3. The flow

```
menu bar left-click ──▶ Selection overlay (all displays) ──Record──▶ Recording ──menu bar click──▶ Editor window
        │                      │ Esc / Space change                    │ ⌥-click = pause             │ Convert
        │                      ▼                                       │ right-click = record menu   ▼
        │                    closed                                    ▼                     Conversion view (same window)
menu bar right-click ──▶ Cog menu                                 Paused (click = resume)     Copy · Show in Finder · drag
```

## 4. Menu bar item (Kap `main/tray.ts`)

| State | Left click | ⌥ + left click | Right click |
|---|---|---|---|
| Idle | Open the selection overlay | (same as left click) | Cog menu |
| Recording | Stop → open editor | Pause | Record menu |
| Paused | Resume | — | Record menu (with Resume) |
| Converting / editor open | Open overlay (Kap blocks only while a "discard?" dialog is up; we match) | | Cog menu |

- No `NSStatusItem.menu` is set; menus are popped up on right click only (`statusItem.popUpMenu`
  equivalent via `button.sendAction(on: [.leftMouseUp, .rightMouseUp])`). Ctrl-click counts as right click.
- Icons: idle = the existing `MenuBarIcon` template. Recording = an animated template (Kap animates a
  loading ring at 20 ms/frame); we draw a stop square inside a ring that fills with elapsed seconds,
  drawn in code, template so it follows the menu bar appearance. Paused = a pause glyph template.
- **Drop files onto the icon** opens them in the editor (Kap `drop-files`), for `.mp4 .mov .m4v`.
- **Cog menu** (Kap order): About Kapt · ― · Settings… (⌘,) · ― · Microphone ▸ (None, System Default
  (name), devices…; checkmarks; hidden until mic permission is granted, as Kap) · ― · Open Video… ·
  Export History · ― · Quit Kapt (⌘Q).
  Kapt adds, below Microphone: **System Audio** (checkbox) — Kap has no system audio.
- **Record menu**: elapsed `m:ss` (disabled item, updated live) · ― · Pause / Resume · Stop · ― · Quit.

## 5. Selection overlay ("cropper")

### 5.1 Windows

- One borderless, non-activating `NSPanel` per display, `level = .screenSaver`, clear, no shadow,
  `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`. Created at launch and on
  `didChangeScreenParametersNotification`, then shown/hidden (perf budget, §1).
- The overlay on the display under the pointer becomes key; the others are shown inactive. Only the key
  display holds a selection: when an overlay loses key status its selection is cleared and it goes back
  to the dimmed "pick" state (Kap `setActive(false)`). Clicking another display moves the session there.
- The overlay closes on Esc, on an active-Space change (Kap subscribes to
  `NSWorkspaceActiveSpaceDidChangeNotification`), and when the app quits. Displays added/removed while
  open get/lose an overlay.
- The app activates itself while the overlay is up (needed for key events) and does not show a Dock icon.

### 5.2 Drawing and editing the selection (Kap `containers/cropper.js`)

- Initial state: whole display dimmed `black @ 0.5`, crosshair cursor. If a selection was saved for this
  display (Kap persists `cropper = {x, y, width, height, ratio, displayId}`), it is restored instead.
- Click-drag anywhere outside the selection starts a new one; the first movement turns into a resize from
  the corner opposite the start point (Kap `startPicking` → `pick` → `resize`). A click without movement
  on an empty overlay does nothing.
- Selection chrome: outside dimmed `@ 0.5`, inside clear; border 1 px white plus 1 px dashed black on top.
- Eight handles, 8 pt white circles with a 1 pt grey border, at corners and edge midpoints. Edge handles
  hidden while the ratio is locked. Cursors: `nwse/nesw/ns/ew-resize`, open hand → closed hand inside.
- While drawing or resizing, a two-line W / H label follows the pointer at a 10 pt offset, flipping sides
  within 40 pt of the right edge and 35 pt of the bottom edge.
- Moving: drag inside; clamped to the display. Handles hide during the move.
- Resizing: crossing over flips the handle (when not ratio-locked). **Shift** held = ratio lock for the
  duration of the drag (restored on key-up). **Option** = resize from centre. Minimum 20 × 20 on mouse-up.
- With the ratio locked, Kap's algorithm applies: the dimension that changed most drives the other, clamped
  to the display edges (port `resize` verbatim, it is unit-testable).
- The ratio shown is the nearest "normal" ratio (`nearest-normal-aspect-ratio`) or else the simplest
  integer ratio (GCD), recomputed after every unlocked change.
- Every committed change (mouse-up, field edit, ratio pick) is saved for the display.

### 5.3 Action bar (Kap `components/action-bar/**`, `containers/action-bar.js`)

- 464 × 64, default position horizontally centred with its top at 80 % of the display height; draggable
  anywhere on the display by its background; position and ratio-lock state persisted (Kap `actionBar`).
- Hidden (opacity 0, 0.2 s ease-out) while the overlay is not key, while the selection is being drawn,
  moved or resized, and once recording is starting.
- **Look (native):** `NSGlassEffectView` (Liquid Glass, macOS 26) with the system corner radius; SF Symbols
  at 18 pt; tooltips and VoiceOver labels on every control. Layout and spacing are Kap's.
- **Main mode**, left to right, Kap's positions (Crop at 32 pt from the left, Fullscreen 56 pt right of the
  Record button, etc.):
  `Crop` (`crop`) → advanced mode · `Applications` (`macwindow.on.rectangle`) menu ·
  **Record button** · `Fullscreen` toggle (`arrow.up.left.and.arrow.down.right` / exit) · `More` (`ellipsis`)
  → the cog menu (§4).
  - Applications menu: on-screen apps with a normal window (from `SCShareableContent`), each with its app
    icon, sorted by recent activation, the selected one checked. Picking one activates that app, waits
    300 ms (Kap), then sets the selection to its frontmost window's frame on that display and moves the
    overlay focus there. Any manual edit clears the "selected app".
  - Fullscreen: selection = whole display, handles hidden, edits disabled; toggling back restores the
    previous selection.
- **Advanced mode** (0.2 s cross-fade; the outgoing side fades first): `Back` (`chevron.left`) ·
  ratio pop-up (`16:9, 5:4, 5:3, 4:3, 3:2, 1:1`, plus `Custom n:m` when the current ratio is not listed) ·
  ratio-lock toggle (`link`, accent-filled when locked) · **Record button** · W field · swap button
  (`arrow.left.arrow.right`) · H field. Fields are 64 × 32 native `NSTextField`s accepting arithmetic
  (`1280/2`, as Kap's `string-math`); out-of-range input shakes the field and is clamped to 20…display size.
  Picking a ratio applies it (keeping the width where possible) and turns the lock on, as Kap.
- **Record button**: 64 × 64 hit area, 48 pt ring with a 2 pt border, 24 pt red dot. Without a selection
  it is a hollow ring and does nothing. Mouse-down starts recording (Kap uses mouse-down, not click).
  Keyboard: focusable; Return/Space start. When a mic is selected, two ripple rings pulse (1.8 s, scale
  1 → 1.3 fading out, second offset 0.9 s) while the input level is above Kap's threshold.
- Keyboard on the overlay: Esc closes; Return records (Kapt addition, harmless to Kap habits);
  arrow keys nudge 1 pt, Shift 10 pt (addition).

### 5.4 Recording state

- On Record: action bar fades out, handles hide, the dim animates to `@ 0.1` (0.5 s ease-in-out), the
  overlay ignores mouse events and joins all Spaces (Kap `disableCroppers`). The dashed border stays.
- The overlay windows are excluded from capture (`SCContentFilter` excluding Kapt's own windows), so the
  dim and border never appear in the video.
- Stop (menu bar click, record menu, or the global shortcut) closes the overlay and opens the editor.

## 6. Editor window (Kap `main/windows/editor.ts`, `components/editor/**`)

### 6.1 Window

- Titled window with a transparent, hidden title bar (traffic lights over the video), dark appearance
  forced (Kap is always dark), window-background vibrancy, min 360 × 392. Initial size: the video's aspect
  fitted into 900 × (506 + 48 options bar), never larger than 80 % of the visible screen.
- Title (for Mission Control/Window menu) = the recording name `Kapt <date> at <time>`.
- New recordings mark the window edited (dot in the close button). Closing asks
  **"Are you sure that you want to discard this recording?"** / "You will no longer be able to edit and
  export the original recording." [Discard] [Cancel] (Kap text). Opened files don't ask.
- File menu adds **Save Original…** (⌘S) for new recordings: save panel, copy the `.mov` (clone).
- The Dock icon appears while any editor or Export History window is open, and hides again after
  (Kap `utils/dock.ts`). The app stays a menu bar app otherwise (`LSUIElement` + activation policy switching).
- One editor per file; opening the same file again focuses it.

### 6.2 Video and play bar

- `AVPlayerLayer` filling the area above the options bar, aspect-fit, black letterbox.
- Hovering the video reveals the controls over a bottom gradient (fade 0.2 s), as Kap:
  left: play/pause (26 pt, white with shadow) and current time `m:ss`; centre: the trim bar; right:
  duration and mute (disabled if the file has no audio). Space toggles play.
- Trim bar (Kap `play-bar.tsx`): 4 pt track `white @ 0.2`, 4 pt radius; selected range filled with Kap's
  gradient `#9300ff → #5272e2 → #05e6b5`; playhead; two white 5 × 16 handles, 2 pt radius. Dragging a
  handle seeks to it. Clicking the track seeks. Playback loops inside the trimmed range.
- Hovering the track shows a 132 × 88 thumbnail with a time label above the pointer
  (`AVAssetImageGenerator`, cached per 0.1 s); the label shows time relative to the trim start inside
  the range, absolute outside, as Kap.
- Additions that don't change Kap habits: I / O set in/out at the playhead; ← / → step a frame.

### 6.3 Options bar (48 pt, Kap `options/left.tsx`, `options/right.tsx`)

Left: **Size** label · W field · H field (linked to the source ratio, clamped to 1…source size, arithmetic
input, shake on invalid) · size presets pop-up showing `N%` with items `W x H (Original)`, `75%`, `50%`,
`33%`, `25%`, `20%`, `10%` (and `Custom` when none matches) · **FPS** label · FPS pop-up (Kap uses a
slider pop-over from 5 to the source fps; we use a native pop-up with 5, 10, 12, 15, 20, 24, 25, 30, 50, 60
capped at the source fps — same information, native control).
Right: **Format** pop-up (`GIF`, `MP4 (H.264)`, `MP4 (HEVC)`) · **Destination** pop-up
(`Save to Disk`, `Copy to Clipboard`, ` Open With ▸` apps that open the format) · estimated size
`≈ 1.2 MB` (Kapt addition, MVP spec §5.4) · **Convert** button (default button, ⌘↩).
Native small controls (`.controlSize(.small)`), dark appearance.

- The last format and destination are remembered (Kap `editorOptions`), and GIF size/fps defaults follow
  the MVP spec (GIF at 1× and 15 fps; video at full resolution and source fps).

### 6.4 Conversion view (Kap `components/editor/conversion/**`)

Clicking Convert switches the same window to a 370 pt wide centred column:

- Title bar row: Back/Cancel on the left; while converting it reads **Cancel** (Esc, asks
  "Are you sure you want to discard this conversion?" / "Any progress will be lost." [Discard]);
  when done it offers **Copy** (GIF also writes `com.compuserve.gif` data) and **Show in Finder**;
  on failure **Retry**.
- A preview frame of the clip with a progress ring/bar over it; when done the preview is a drag source for
  the exported file (Kap drags from the Exports window; we allow it here too).
- Details: file name with extension, format, size, dimensions, fps, duration; the error message on failure.
- Destination behaviour: **Save to Disk** shows a save panel (sheet) defaulting to the last-used folder,
  else the Settings "Save to…" folder (default `~/Movies/Kapt`; Kap's is `~/Movies/Kaptures`), named `Kapt <date> at <time>.<ext>`; a notification
  "File saved successfully!" that reveals the file on click. **Copy to Clipboard** skips the panel.
  **Open With** opens the export in the chosen app.
- Back returns to the editor with the options intact; the window can export again with other settings.

## 7. Other windows

### 7.1 Export History (Kap `main/windows/exports.ts`, `components/exports/**`)

320 × 360, not resizable, hidden-inset title "Exports", vibrancy. A list of exports from this app session
and persisted ones (last 50), newest first, 80 pt rows: 48 × 48 thumbnail (spinner/progress while
converting, cancel button on hover), file name, subtitle (status or size and date). Click = Show in Finder;
drag the row = drag the file. Opened from the cog menu.

### 7.2 Settings (Kap `preferences/categories/general.js`, native `Settings` scene)

One "General" pane, Kap's items and wording where they apply:
Show cursor (Highlight clicks as a child) · Keyboard shortcuts (on/off, plus a recorder for "Toggle Kapt",
`sindresorhus/KeyboardShortcuts`, default unset as Kap) · Loop exports · Audio recording (input device as
a child) · **System audio** (Kapt) · Capture frame rate (30 / 60) · Start automatically
(`SMAppService`) · Save to… (Choose) · Lossy GIF compression.
The global shortcut toggles: idle → open overlay; overlay open → start recording if a selection exists;
recording → stop.

### 7.3 Onboarding / permissions

On the first overlay open without Screen Recording permission: alert explaining why, [Open System Settings]
deep link, and that macOS may need a relaunch (Kap `ensureScreenCapturePermissions`). With the mic enabled
but not permitted: Kap's dialog text ("Kapt cannot access the microphone." … [Open System Settings]
[Continue]); Continue turns mic recording off.

## 8. Deliberate differences from Kap

| Kap | Kapt | Why |
|---|---|---|
| Web-styled flat widgets, custom SVG icons | Native controls, Liquid Glass bar, SF Symbols | Owner's choice B |
| Light/dark-styled cropper bar; editor always dark | Same | — |
| FPS slider pop-over | FPS pop-up | Native control; same values |
| No system audio | System Audio in cog menu and Settings | ScreenCaptureKit makes it cheap; 38 👍 Kap request |
| Format list depends on plugins | GIF, MP4 H.264, MP4 HEVC | MVP spec |
| Window snapping only via Applications menu | Same (hover-highlight-to-snap dropped from the MVP spec) | One-to-one parity; can return later |
| Estimated size absent | `≈ size` next to Convert | Does not change any Kap habit |
| Default folder `~/Movies/Kaptures` | `~/Movies/Kapt` | Name |

## 9. Architecture

```
App/
├─ AppDelegate.swift                 # activation policy, Dock show/hide, lifecycle
├─ MenuBar/StatusItemController.swift  # click routing per state, icons, cog & record menus, drop files
├─ Session/SessionCoordinator.swift  # owns SessionState, ScreenRecorder; overlay → recording → editor
├─ Selection/
│  ├─ OverlayController.swift        # panels per display, key/active handling, Space change
│  ├─ OverlayView.swift              # AppKit NSView: dim, border, handles, cursors, size label
│  ├─ ActionBar/ (SwiftUI in NSHostingView inside the glass view)
│  └─ SelectionModel.swift           # @Observable; uses KaptCore.CropperGeometry
├─ Editor/  EditorWindowController, PlayerView, TrimBar, OptionsBar, ConversionView (SwiftUI + AVKit layer)
├─ Exports/ ExportHistoryWindow, ExportStore (JSON in Application Support)
├─ Settings/ SettingsView, Defaults keys
└─ Resources/
Packages/KaptCore/Sources/KaptCore/Selection/
   CropperGeometry.swift             # pure port of Kap's resize/move/ratio/clamp math, unit-tested
   AspectRatio.swift                 # nearest-normal ratio + GCD fallback, unit-tested
   ArithmeticInput.swift             # "1280/2" parser for fields, unit-tested
```

- The overlay drawing is AppKit (`NSView` + `NSTrackingArea`, cursor rects) for precise, fast mouse
  handling; the action bar, editor options and windows are SwiftUI.
- `DevRecorderController` is deleted; `--dev-record-seconds` moves to `SessionCoordinator` for scripted
  end-to-end runs.
- Persistence: `UserDefaults` (`@AppStorage`) for cropper/action bar/editor options/settings.

### 9.1 Lifecycles (as Kap: capture, editing and exporting are separate)

- `SessionState` shrinks to the capture lifecycle: `idle → selecting → starting → recording ⇄ paused →
  finishing → idle`. Finishing hands the `.mov` to `EditorController.open(url, isNewRecording: true)` and
  the session is idle again, so a new selection can start while editors are open or exports run
  (Kap allows this). `editing`/`exporting` cases are removed.
- Editors are per-file documents (`EditorDocument`: source URL, options, trim, `isNewRecording`).
- Exports live in a global `ExportQueue` (`@Observable`, main actor) that both the conversion view and
  Export History observe. Closing an editor does **not** cancel its running exports (Kap's conversions
  live in the main process, not the window). The conversion view's Cancel does.
- The intermediate `.mov` of a new recording is deleted when its editor is closed (after the discard
  confirmation) **and** no export from it is still running; otherwise when the last such export ends.
  Temp recordings left over from a crash are removed at launch.

## 10. Testing

- Unit (KaptCore): `CropperGeometry` against cases replayed from Kap's algorithm (ratio-locked resize from
  each handle, from centre, clamping at each edge, flip-over), `AspectRatio`, `ArithmeticInput`,
  size-preset math (Kap's `ceil`/`floor` rule), `SessionState` transitions for the new click routing.
- UI smoke: an XCUITest-free scripted run via `--dev-record-seconds` still produces an editor window.
- Manual checklist in `docs/testing.md`: every row of §4, §5, §6 tables on a single display, two displays
  at different scales, a Space switch while the overlay is up, light and dark mode, and a check that no
  overlay or menu shows in the recorded file.

## 11. Milestones (one PR each)

1. Menu bar routing + session coordinator + overlay windows with drawing/editing and the size label.
2. Action bar: main + advanced modes, Applications menu, fullscreen, record button, persistence.
3. Recording state (dim, exclusion, record menu, pause/resume, animated icon) → editor hand-off.
4. Editor: window, player, trim bar with thumbnails, options bar, size estimate.
5. Conversion view + destinations (Save panel, Copy, Open With) + notification + Save Original.
6. Export History window, Settings, global shortcut, permissions flow, drop-to-open, Dock policy.

## 12. Calls made by Claude (owner may override)

- Liquid Glass (`NSGlassEffectView`) for the action bar; editor forced dark as Kap.
- FPS pop-up instead of Kap's slider pop-over.
- Hover-to-snap windows (MVP spec "Kapt+") dropped in favour of Kap's Applications menu only.
- Export History and Settings are in scope (they are part of Kap's cog menu); plugins are not. This
  overrides the MVP spec's "recording history" non-goal, because parity now includes the cog menu.
- Recording icon follows Kap (animated, no elapsed-time text in the menu bar); the elapsed time is in the
  record menu, as Kap. This overrides the MVP spec's "shows the elapsed time" in the menu bar.
- MVP "Kapt+" extras that Kap doesn't have and that would move or add Kap controls are dropped: Show
  Pointer / Highlight Clicks / Frame Rate in the cog menu (they stay in Settings, as Kap), Cancel in the
  record menu (closing the editor discards, as Kap), the per-export "Smaller file" toggle (Settings →
  Lossy GIF compression, as Kap), ⌘E (Convert is the default button, ⌘↩). Kept: System Audio, size
  estimate, I/O and frame-step keys, arrow nudge, Return to record, Reduce Motion for all animations.
- The Save panel opens when Convert is clicked, before converting (Kap `save-file-plugin.ts`).
- Default save folder `~/Movies/Kapt`.

## 13. Left to the builder

Exact SF Symbol choices, the recording icon animation frames, thumbnail cache sizing, and the precise
pop-up widths inside the 48 pt options bar, as long as positions and order match Kap.
