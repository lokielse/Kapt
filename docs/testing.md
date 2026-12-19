# Manual UI test checklist

Run before each release, on a build signed with a stable identity (ad-hoc builds lose the Screen
Recording permission on every rebuild). Reference: `docs/superpowers/specs/2026-12-19-kapt-kap-ui-design.md`.

## Permissions (fresh state: `tccutil reset ScreenCapture dev.soo.kapt`, `tccutil reset Microphone dev.soo.kapt`)

- [ ] First click without Screen Recording permission shows only the macOS prompt (no Kapt alert on top)
- [ ] Clicking again after denying shows Kapt's explanation, and its button opens System Settings
- [ ] With Audio recording on and the microphone denied, the overlay shows Kap's dialog; Continue turns audio recording off

## Menu bar (spec §4)

- [ ] Idle: left click opens the overlay; a second left click closes it; right click (and ctrl-click) shows the cog menu
- [ ] Cog menu order: About · Settings… · Microphone ▸ (only with mic permission) · System Audio · Open Video… · Export History · Quit
- [ ] Recording: left click stops and opens the editor; ⌥-click pauses; right click shows elapsed time, Pause, Stop, Quit
- [ ] Paused: the icon shows a pause glyph; left click resumes; elapsed time excludes the pause
- [ ] Double-clicking quickly while recording starts or stops does not start a second recording
- [ ] Dropping an .mp4/.mov on the icon opens it in the editor; other files are refused

## Selection overlay (spec §5)

- [ ] Opens in well under a second (Console: subsystem `dev.soo.kapt`, "Overlay shown in … ms" < 150)
- [ ] All displays dim; the display under the pointer gets focus and its last selection back
- [ ] Drawing in any direction; eight handles; resizing past the opposite edge flips; minimum 20 × 20
- [ ] Shift locks the ratio while held; Option resizes from the centre; both together near every edge stay on screen
- [ ] W / H label follows the pointer and flips near the right and bottom edges
- [ ] Moving stops at the display edges; arrow keys nudge 1 pt, Shift+arrow 10 pt
- [ ] Drawing on a second display clears the first; two displays at different scales record the right area
- [ ] Switching Spaces closes the overlay; Esc closes it (also when the action bar has focus)

## Action bar (spec §5.3)

- [ ] 464 × 64, centred at 80 % height; dragging it moves it; the position survives a relaunch
- [ ] Hidden while drawing, moving or resizing, and on the unfocused display
- [ ] Record button is hollow without a selection; fires on mouse-down; Return records
- [ ] With a microphone selected, ripples pulse while speaking
- [ ] Crop ↔ advanced mode cross-fade; ratio presets apply and lock; Custom n:m shows after a free drag
- [ ] Lock hides the edge handles; swap swaps W/H; typing `1280/2`, `abc`, `99999`, `0` shakes and clamps or restores
- [ ] Applications menu lists apps with windows; picking one activates it and selects its window on the right display
- [ ] Fullscreen selects the whole display and hides handles; toggling restores the previous selection

## Recording (spec §5.4)

- [ ] The dim drops to 10 % and the overlay ignores the mouse; other displays' overlays disappear
- [ ] The recorded file shows exactly the selected area and no overlay, border, bar or menu in any frame
- [ ] Show cursor, Highlight clicks, 60 FPS, System audio and the microphone settings take effect

## Editor (spec §6)

- [ ] Opens in front of other apps after stopping, with no Dock icon; size fits the video; the close button shows the edited dot
- [ ] Hover shows play/pause, times, trim bar with the Kap gradient, mute (disabled without audio)
- [ ] Dragging handles trims and seeks; hovering the track shows a thumbnail and time; playback loops in the range
- [ ] Space, I, O, ←, → work; typing in size fields doesn't trigger them
- [ ] Size presets show `W x H (Original)` … `(10%)`; W/H stay linked; FPS list stops at the recording's fps
- [ ] Switching to GIF picks 1× size and 15 fps unless size/fps were edited; format and destination survive a relaunch
- [ ] The ≈ size estimate updates about half a second after a change
- [ ] Closing a new recording asks to discard (Kap wording); opened files close without asking
- [ ] File ▸ Save Original… (⌘S) saves the .mov

## Conversion (spec §6.4)

- [ ] Save to Disk asks for a location first (default ~/Movies/Kapt, then the last folder), then converts; the notification reveals the file
- [ ] Copy to Clipboard: a GIF pastes animated into Slack/Messages; an MP4 pastes as a file
- [ ] Open With opens the result in the chosen app
- [ ] Cancel (and Esc) asks to discard and leaves no partial file; Retry works after a failure; Back returns with options intact
- [ ] The finished preview drags into Finder and other apps
- [ ] Closing the editor mid-conversion: the conversion finishes, then the recording is deleted from ~/Library/Caches/dev.soo.kapt/Recordings

## Export History and Settings (spec §7)

- [ ] Lists running and past exports (persisted, 50 max); click reveals; drag works; running rows cancel on hover
- [ ] Every Settings item persists; Start automatically registers a login item; the Toggle Kapt shortcut opens → records → stops
- [ ] Light and dark mode both look right (editor stays dark)
