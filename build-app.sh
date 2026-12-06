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

# Ad-hoc signature. macOS ties the Accessibility grant to the signature,
# so after a rebuild you may need to re-enable Pluck in System Settings.
codesign --force --sign - --identifier com.danleach.Pluck "$APP"

echo "Built $PWD/$APP"
