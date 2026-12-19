<div align="center">

<img src="docs/images/icon.png" width="128" height="128" alt="Kapt app icon">

# Kapt

**Record your screen. Get a small, sharp GIF or MP4.**

A free, open-source **screen recorder for macOS**: select an area, record, trim, export.
A native Swift successor to [Kap](https://github.com/wulkano/Kap) with the same simple workflow,
built on **ScreenCaptureKit**, with MP4s up to **3.4× smaller** than Kap's and GIFs encoded by **gifski**.

[![Download for macOS](https://img.shields.io/github/v/release/lokielse/Kapt?label=Download&logo=apple&color=ff453a)](https://github.com/lokielse/Kapt/releases/latest/download/Kapt.dmg)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-M1%20or%20later-black)
![Swift](https://img.shields.io/badge/Swift-6-orange?logo=swift&logoColor=white)
[![CI](https://github.com/lokielse/Kapt/actions/workflows/ci.yml/badge.svg)](https://github.com/lokielse/Kapt/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

## Why Kapt?

Kap is the go-to tool for the short clips developers drop into pull requests, issues and docs: drag
a rectangle, hit record, get a file that is small enough to attach and sharp enough to read. But Kap
is no longer maintained. Its most-upvoted open issues are recording errors ([wulkano/Kap#1059](https://github.com/wulkano/Kap/issues/1059)), a slow
selection overlay ([#1125](https://github.com/wulkano/Kap/issues/1125)) and breakage on new macOS versions ([#1063](https://github.com/wulkano/Kap/issues/1063)).

Kapt keeps Kap's workflow and look, and rebuilds everything underneath:

- **Smaller files, same sharpness.** Exports are tuned for screen content (constant quality, no B-frames, long keyframe interval). On a scrolling code editor, Kapt's MP4 is **3.4× smaller** than Kap's at higher measured quality.
- **Native and fast.** Swift, ScreenCaptureKit and AVFoundation with hardware encoding. No Electron, no bundled ffmpeg.
- **System audio built in.** Record what your Mac plays and your microphone, without installing an audio driver.
- **Nothing to install.** Everything Kapt needs ships inside the app.

## Smaller files, measured

Kapt's exporter against Kap's own settings (`ffmpeg -c:v libx264`, CRF 23) on 1440p screen recordings.
Quality is [VMAF](https://github.com/Netflix/vmaf) (0–100, higher is better; about 6 points is a visible difference).

| Clip | Kap | Kapt | Result |
|---|---:|---:|---|
| Code editor, scrolling | 4341 KB · VMAF 97.0 | **1283 KB** · VMAF 98.5 | 3.4× smaller, sharper |
| Static editor, moving pointer | 155 KB · VMAF 96.3 | **145 KB** · VMAF 95.4 | 6% smaller, within 1 VMAF point |

For GIF, gifski was 43–48% smaller than Kap's palettegen + gifsicle on motion and on par on static
content; its per-frame palettes also target the banding Kap shows on gradients and photos. Method, raw numbers and caveats:
[docs/research/2026-12-18-encoder-benchmark.md](docs/research/2026-12-18-encoder-benchmark.md).

## Features

- 🎯 **Select any area**: drag a rectangle, resize with handles, pick an app's window, or the whole display; aspect-ratio presets and exact sizes
- 🎬 **Record at 30 or 60 fps** at native Retina resolution, with pause and resume; Kapt's own windows never appear in the recording
- 🖱️ **Show the pointer and highlight clicks**, or hide them
- 🔊 **System audio and microphone**, recorded as separate tracks and mixed on export
- ✂️ **Trim** the start and end in a preview editor
- 📦 **Export to GIF, MP4 (H.264) or MP4 (HEVC)** with frame rate and size options and an estimated file size before you export
- 📋 **Copy, save or drag** the exported file straight into a browser, chat or issue
- 🗂️ **Export history** and drag-to-open: drop a video on the menu bar icon to edit it
- ⌨️ **Global shortcut** to start and stop; a menu bar app with no Dock icon

Kapt is pre-release: the [roadmap](#roadmap) shows what works today.

## Roadmap

Kapt is in active development. Website: [kapt.soo.dev](https://kapt.soo.dev).

- [x] Recording engine: ScreenCaptureKit capture, pause/resume, system audio + microphone
- [x] Export engine: tuned MP4 (H.264/HEVC) and gifski GIF, benchmarked against Kap
- [x] Release pipeline: release-please, signed DMG on GitHub Releases
- [x] Selection overlay and recording controls, with Kap's interaction model
- [x] Editor: trim, export options, size estimate, post-export actions
- [x] Export history, settings, global shortcut, launch at login
- [ ] Automatic updates (Sparkle) and a Homebrew cask

## Using Kapt

Kapt works like Kap, so Kap users can switch without relearning anything:

| | |
|---|---|
| **Click** the menu bar icon | Open the selection overlay. Drag an area, or use the bar: crop (exact size and ratio), app windows, fullscreen, record |
| **Right-click** the menu bar icon | Settings, microphone, system audio, Open Video…, Export History, Quit |
| **While recording**: click / ⌥-click / right-click | Stop / pause / menu with the elapsed time |
| In the overlay | **Shift** locks the ratio, **Option** resizes from the centre, arrow keys nudge, **Return** records, **Esc** closes |
| In the editor | Hover the video to trim; **Space** plays, **I**/**O** set in and out, ←/→ step a frame; pick size, FPS, format and destination, then **Convert** |

## Is Kapt right for you?

| ✅ Good fit if you… | ❌ Look elsewhere if you need… |
|---|---|
| Record short demos for pull requests, issues and docs | An Intel Mac or macOS 15 and earlier |
| Want small files that stay readable | A webcam overlay, annotations or editing beyond trim |
| Liked Kap and want it native and maintained | WebM, AV1 or APNG export |
| Want system audio without extra drivers | Kap plugins or built-in upload services |

## Install

Requires an **Apple Silicon Mac** (M1 or later) with **macOS 26 or later**.

**Easiest: one line in Terminal** (no security warning, also used to update):

```sh
curl -fsSL https://raw.githubusercontent.com/lokielse/Kapt/main/scripts/install.sh | bash
```

**Or download the disk image:**

1. **[Download Kapt.dmg](https://github.com/lokielse/Kapt/releases/latest/download/Kapt.dmg)**, open it and **drag Kapt onto the Applications folder**.
2. Open Kapt from Applications. Because the app isn't signed with a paid Apple Developer ID yet, macOS blocks it the first time: click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   **Or in Terminal:** `xattr -dr com.apple.quarantine /Applications/Kapt.app`
3. Click the Kapt icon in the menu bar and allow **Screen Recording** when macOS asks.

After an update, allow Screen Recording again: each unsigned version looks like a new app to macOS. The
install script resets the old permission for you.

📖 **[Step-by-step install guide and troubleshooting](docs/install.md)**: the "damaged and can't be
opened" message, Screen Recording after updates, and uninstalling. Automatic updates and a Homebrew cask
follow once Kapt is signed. You can also [build from source](#build-from-source).

## FAQ

**Is Kapt a fork of Kap?**
No. It is a new app written from scratch in Swift that follows Kap's design. It shares no code with
Kap, does not run Kap plugins, and is not affiliated with Kap's authors.

**Do I need to install ffmpeg?**
No. Video goes through Apple's hardware encoders. GIFs are made by
[gifski](https://github.com/ImageOptim/gifski), which ships inside the app.

**Why macOS 26 or later?**
About 78% of Macs that run Homebrew are on macOS 26 or 27 (Homebrew's 90-day analytics). Targeting
only current macOS lets Kapt use the newest ScreenCaptureKit and SwiftUI APIs without fallback code,
which keeps it small and reliable.

**Why no WebM or AV1?**
Few Kap users asked for them (the WebM requests have 2–3 reactions, AV1 none), and MP4 H.264 plays
everywhere: browsers, GitHub, Slack.

**Why does macOS warn me when I open Kapt?**
Signing and notarizing require a paid Apple Developer membership, which Kapt doesn't have yet. The DMG
is built by GitHub Actions straight from this repository's source; you can also build it yourself.
See the [install guide](docs/install.md).

**Does Kapt upload anything?**
No. Recordings stay on your Mac. There is no account and no telemetry.

## Build from source

You need Xcode 26 or later (the `Makefile` points `DEVELOPER_DIR` at `/Applications/Xcode.app`) and Homebrew.

```sh
brew install xcodegen gifski ffmpeg   # gifski: GIF tests; ffmpeg: benchmarks only (never shipped)
make test       # KaptCore unit and integration tests
make project    # generate Kapt.xcodeproj from project.yml
make gifski     # download the CI-built gifski helper into App/Resources/Helpers
make app        # Debug build of Kapt.app into build/
make dist       # Release build, signed, packaged as build/Kapt.dmg
make icon       # regenerate the app icon from scripts/make-icon.swift
make bench      # export benchmark against Kap's settings (needs ffmpeg with VMAF)
```

The app ships a gifski binary built by the [`Build gifski`](.github/workflows/gifski.yml) workflow
and pinned by checksum in `scripts/gifski.lock`, so contributors don't need a Rust toolchain.
Homebrew's gifski links against ffmpeg and is only used by the tests.

### Code signing for local builds

macOS ties the Screen Recording permission to the app's code signature. Ad-hoc signed builds get a new
signature on every rebuild, so you would have to grant the permission again each time. Create
`Config/Local.xcconfig` (git-ignored) with a stable identity:

```
DEVELOPMENT_TEAM = YOURTEAMID
CODE_SIGN_IDENTITY = Apple Development
```

To reset the permission while testing: `tccutil reset ScreenCapture dev.soo.kapt`.

### CI and releases

CI (`.github/workflows/ci.yml`) runs the tests and packages an ad-hoc signed `Kapt.dmg` (kept as a build
artifact) on an Apple Silicon runner for every pull request and every push to `main`.

Releases are automated with [release-please](https://github.com/googleapis/release-please), driven by
[Conventional Commits](https://www.conventionalcommits.org/) on `main`:

- `fix: …` bumps the patch version and `feat: …` the minor version (before 1.0, `feat!:` also bumps the minor version). `docs:`, `ci:`, `chore:`, `refactor:` and `test:` don't trigger a release.
- With squash merges, the **pull request title** becomes the commit message, so write it in that form.
- release-please keeps a "chore(main): release x.y.z" pull request open with the next version, `CHANGELOG.md` and the version in `project.yml`. Merging it creates the tag and a draft release; the `Release` workflow tests, builds and attaches `Kapt.dmg` and its SHA-256 checksum, and only then publishes the release. If packaging fails, the draft stays hidden until the failed job is re-run.

The release build is signed with a Developer ID and notarized when these repository secrets are set;
without them it is ad-hoc signed and the workflow logs a warning.

| Secret | Contents |
|---|---|
| `DEVELOPER_ID_CERT_P12` | Base64 of the "Developer ID Application" certificate exported as `.p12` |
| `DEVELOPER_ID_CERT_PASSWORD` | Password of that `.p12` |
| `NOTARY_KEY_P8` | App Store Connect API key (`.p8` file contents) for `notarytool` |
| `NOTARY_KEY_ID` / `NOTARY_ISSUER_ID` | Key ID and issuer ID of that API key |

## License

[MIT](LICENSE). Kapt bundles [gifski](https://github.com/ImageOptim/gifski) (AGPL-3.0) as a separate,
unmodified executable; its license ships in `Kapt.app/Contents/Resources/Licenses/`.

---

<sub>Kapt is an independent project. It is not affiliated with or endorsed by Kap or its authors (wulkano). macOS is a trademark of Apple Inc.</sub>
