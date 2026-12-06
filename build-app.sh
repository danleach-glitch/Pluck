#!/bin/zsh
# Builds EasyCopy.app into ./dist. Usage: ./build-app.sh
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/EasyCopy"

APP="dist/EasyCopy.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/EasyCopy"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature. macOS ties the Accessibility grant to the signature,
# so after a rebuild you may need to re-enable EasyCopy in System Settings.
codesign --force --sign - --identifier com.danleach.EasyCopy "$APP"

echo "Built $PWD/$APP"
