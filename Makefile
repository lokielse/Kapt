export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

.PHONY: test project app gifski bench

test:
	cd Packages/KaptCore && swift test --no-parallel  # media tests share the hardware encoder; parallel runs exhaust VT sessions

project:
	xcodegen generate

app:
	xcodebuild -project Kapt.xcodeproj -scheme Kapt -configuration Debug -derivedDataPath build build

gifski:
	scripts/fetch-gifski.sh

bench:
	scripts/bench/kapt.sh
