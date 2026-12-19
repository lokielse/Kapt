export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

.PHONY: test project app gifski dist bench

test:
	cd Packages/KaptCore && swift test --no-parallel  # media tests share the hardware encoder; parallel runs exhaust VT sessions

project:
	xcodegen generate

app:
	xcodebuild -project Kapt.xcodeproj -scheme Kapt -configuration Debug -derivedDataPath build build

gifski:
	scripts/fetch-gifski.sh

# Release build + build/Kapt.dmg. Ad-hoc signed unless KAPT_SIGN_IDENTITY is set (see the script).
dist: project gifski
	scripts/release/package.sh

bench:
	scripts/bench/kapt.sh
