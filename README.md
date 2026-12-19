# Kapt

A native macOS screen recorder, built as a successor to the unmaintained [Kap](https://github.com/wulkano/Kap).
Select an area, record, trim, and export a small, sharp GIF or MP4. Written in Swift with
ScreenCaptureKit and AVFoundation; requires macOS 26 on Apple Silicon.

> Status: early development. See [`docs/superpowers/specs/2026-12-18-kapt-mvp-design.md`](docs/superpowers/specs/2026-12-18-kapt-mvp-design.md).

## Development

Requirements: Xcode 26+ (the Makefile points `DEVELOPER_DIR` at `/Applications/Xcode.app`) and Homebrew.

```sh
brew install xcodegen gifski ffmpeg   # gifski: GIF tests; ffmpeg: benchmarks only (never shipped)
make test       # KaptCore unit + integration tests (swift test)
make project    # generate Kapt.xcodeproj from project.yml
make gifski     # download the CI-built gifski helper into App/Resources/Helpers
make app        # build Kapt.app into build/
```

### Code signing for local builds

macOS ties the Screen Recording permission to the app's code signature. Ad-hoc signed builds get a new
signature on every rebuild, so you would have to re-grant permission each time. Create
`Config/Local.xcconfig` (git-ignored) with a stable identity:

```
DEVELOPMENT_TEAM = YOURTEAMID
CODE_SIGN_IDENTITY = Apple Development
```

To reset the permission while testing: `tccutil reset ScreenCapture dev.soo.kapt`.

## License

MIT. Kapt bundles [gifski](https://github.com/ImageOptim/gifski) (AGPL-3.0) as a separate, unmodified
executable; its license ships in `Contents/Resources/Licenses/`.
