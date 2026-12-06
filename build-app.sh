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

# Sparkle (update checks) ships inside the app.
mkdir -p "$APP/Contents/Frameworks"
ditto "$(dirname "$BIN")/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Pluck"

# Sign with a Developer ID if this Mac has one: macOS ties the Accessibility
# grant to the signing team, so it then survives rebuilds. Falls back to an
# ad-hoc signature, which needs Accessibility re-granted after every build.
IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)"
if [[ -n "$IDENTITY" ]]; then
  # Sign Sparkle's helpers inside out, then the app (Sparkle's documented order).
  SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  sign() { codesign --force --options runtime --timestamp --sign "$IDENTITY" "$@"; }
  sign "$SPK/XPCServices/Installer.xpc"
  sign --preserve-metadata=entitlements "$SPK/XPCServices/Downloader.xpc"
  sign "$SPK/Autoupdate"
  sign "$SPK/Updater.app"
  sign "$APP/Contents/Frameworks/Sparkle.framework"
  # iCloud sync needs a Developer ID provisioning profile with iCloud (CloudKit),
  # Push and keychain sharing (docs/ios-sync-setup.md). Without one, Pluck
  # builds without sync and Settings has no iCloud tab.
  PROFILE="${PLUCK_DEVID_PROFILE:-$HOME/.pluck-release/Pluck_Developer_ID.provisionprofile}"
  if [[ -f "$PROFILE" ]]; then
    cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
    sign --entitlements Resources/Pluck-DeveloperID.entitlements "$APP"
  else
    echo "note: no Developer ID provisioning profile at $PROFILE; building without iCloud sync" >&2
    sign "$APP"
  fi
else
  echo "warning: no Developer ID certificate found; signing ad-hoc" >&2
  codesign --force --deep --sign - --identifier com.danleach.Pluck "$APP"
fi

echo "Built $PWD/$APP"
