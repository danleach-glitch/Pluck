#!/bin/zsh
# Builds Pluck.app into ./dist. Usage: ./build-app.sh
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Pluck"

APP="dist/Pluck.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Pluck"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign with a Developer ID if this Mac has one: macOS ties the Accessibility
# grant to the signing team, so it then survives rebuilds. Falls back to an
# ad-hoc signature, which needs Accessibility re-granted after every build.
IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
  echo "warning: no Developer ID certificate found; signing ad-hoc" >&2
  codesign --force --sign - --identifier com.danleach.Pluck "$APP"
fi

echo "Built $PWD/$APP"
