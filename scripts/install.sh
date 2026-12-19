#!/bin/bash
# Install or update Kapt from the latest GitHub release.
#
#   curl -fsSL https://raw.githubusercontent.com/lokielse/Kapt/main/scripts/install.sh | bash
#
# Files downloaded with curl aren't quarantined, so macOS doesn't block the app, which isn't
# notarized yet. On an update it also resets Kapt's Screen Recording permission: each unsigned
# build looks like a new app to macOS, so the old grant would stay switched on but no longer work.
#
# Environment overrides (for testing):
#   KAPT_DMG_URL      where to get the disk image (default: latest release)
#   KAPT_INSTALL_DIR  where to install (default: /Applications)
#   KAPT_NO_OPEN=1    don't launch the app afterwards
set -euo pipefail

DMG_URL="${KAPT_DMG_URL:-https://github.com/lokielse/Kapt/releases/latest/download/Kapt.dmg}"
INSTALL_DIR="${KAPT_INSTALL_DIR:-/Applications}"
APP="$INSTALL_DIR/Kapt.app"
BUNDLE_ID="dev.soo.kapt"

fail() { echo "Error: $*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || fail "Kapt runs on macOS only."
[ "$(uname -m)" = arm64 ] || fail "Kapt needs an Apple Silicon Mac (M1 or later)."
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 26 ] || fail "Kapt needs macOS 26 or later (this Mac has $(sw_vers -productVersion))."

tmp="$(mktemp -d)"
mnt="$tmp/mnt"
cleanup() {
  status=$?
  hdiutil detach -quiet "$mnt" 2>/dev/null || true
  rm -rf "$tmp"
  exit "$status"
}
trap cleanup EXIT

echo "Downloading Kapt..."
curl -fL --progress-bar "$DMG_URL" -o "$tmp/Kapt.dmg"

mkdir -p "$mnt"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$tmp/Kapt.dmg"
[ -d "$mnt/Kapt.app" ] || fail "the disk image doesn't contain Kapt.app."

updating=0
[ -e "$APP" ] && updating=1

if [ -z "${KAPT_INSTALL_DIR:-}" ] && pgrep -xq Kapt; then
  echo "Quitting the running Kapt..."
  osascript -e 'quit app "Kapt"' >/dev/null 2>&1 || true
  sleep 1
fi

# Admin users can write to /Applications; otherwise ask for a password.
sudo=""
if [ ! -w "$INSTALL_DIR" ] || { [ -e "$APP" ] && [ ! -w "$APP" ]; }; then
  echo "Administrator password needed to install into ${INSTALL_DIR}."
  sudo="sudo"
fi

echo "Installing to $APP..."
$sudo rm -rf "$APP"
$sudo ditto "$mnt/Kapt.app" "$APP"
$sudo xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

if [ "$updating" = 1 ] && [ -z "${KAPT_INSTALL_DIR:-}" ]; then
  # The previous build's grant no longer matches; clear it so macOS asks again on the next recording.
  tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset Microphone "$BUNDLE_ID" >/dev/null 2>&1 || true
fi

version="$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "?")"
echo "Kapt $version installed."

if [ "${KAPT_NO_OPEN:-}" != 1 ]; then
  open "$APP"
  echo "Kapt is running in the menu bar. Click its icon and allow Screen Recording when macOS asks."
fi
