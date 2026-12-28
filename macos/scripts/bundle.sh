#!/bin/bash
# Builds ClaudeUsageBar.app (release, hardened runtime) into macos/build/.
# Usage: scripts/bundle.sh [--install] [--universal] [--zip]
#   --install    copy it to ~/Applications (a dev build; put release builds in /Applications)
#   --universal  Apple Silicon + Intel in one app (for downloads)
#   --zip        also make build/ClaudeUsage-<version>.zip for a GitHub release
# VERSION=x.y.z sets the version (default 0.2.0).
# SIGN_IDENTITY=<name or SHA-1> signs with a stable identity (see scripts/codesign-args.sh); without
# it the app is signed ad hoc and a warning is printed.
set -euo pipefail
cd "$(dirname "$0")/.."

INSTALL=0; UNIVERSAL=0; ZIP=0
for a in "$@"; do case "$a" in --install) INSTALL=1;; --universal) UNIVERSAL=1;; --zip) ZIP=1;; esac; done
ARCH=(); [[ $UNIVERSAL -eq 1 ]] && ARCH=(--arch arm64 --arch x86_64)

swift build -c release --product ClaudeUsageBar ${ARCH[@]+"${ARCH[@]}"}
BIN="$(swift build -c release --product ClaudeUsageBar ${ARCH[@]+"${ARCH[@]}"} --show-bin-path)/ClaudeUsageBar"

APP="build/ClaudeUsageBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeUsageBar"

VERSION="${VERSION:-0.2.0}"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.claude-usage-bar</string>
  <key>CFBundleName</key><string>Claude Usage</string>
  <key>CFBundleDisplayName</key><string>Claude Usage</string>
  <key>CFBundleExecutable</key><string>ClaudeUsageBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Hardened runtime, no entitlement exceptions. Keychain items are tied to the signature: with
# SIGN_IDENTITY a rebuild keeps access; ad hoc, macOS asks again after each rebuild.
source scripts/codesign-args.sh
ARGS=(); while IFS= read -r line; do ARGS+=("$line"); done < <(codesign_args scripts/ClaudeUsageBar.entitlements)
codesign "${ARGS[@]}" "$APP"
codesign --verify --strict --verbose=1 "$APP"
echo "Built $(pwd)/$APP"

if [[ $ZIP -eq 1 ]]; then
  ZIPFILE="build/ClaudeUsage-${VERSION}.zip"
  rm -f "$ZIPFILE"
  # No extended attributes: they'd become "._" files that Terminal's `unzip` leaves inside the app,
  # which breaks its signature (the app then won't read the Keychain).
  ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIPFILE"
  echo "Zipped $(pwd)/$ZIPFILE ($(lipo -archs "$APP/Contents/MacOS/ClaudeUsageBar"))"
fi

if [[ $INSTALL -eq 1 ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/ClaudeUsageBar.app"
  cp -R "$APP" "$HOME/Applications/"
  echo "Installed to ~/Applications/ClaudeUsageBar.app"
fi
