#!/bin/zsh
# Builds the Mac App Store version: sandboxed, universal, without Sparkle, and
# packaged as dist-appstore/Pluck.pkg, signed for upload.
#
# Needs, in ~/.pluck-release/appstore (APPSTORE_DIR to override):
#   pluck-signing.keychain-db + keychain-password   the App Store certificates
#   Pluck_Mac_App_Store.provisionprofile   with iCloud (CloudKit) and Push enabled
#
# Usage: scripts/build-appstore.sh [--upload]
#   --upload sends the package to App Store Connect with the API key in
#   ~/.flexarr-release/apple.env (APPLE_ENV to override).
set -euo pipefail
cd "$(dirname "$0")/.."

DIR="${APPSTORE_DIR:-$HOME/.pluck-release/appstore}"
KC="$DIR/pluck-signing.keychain-db"
APP_ID="3rd Party Mac Developer Application: Dan Leach (KZRA8PTJ5Z)"
PKG_ID="3rd Party Mac Developer Installer: Dan Leach (KZRA8PTJ5Z)"
OUT="dist-appstore"
APP="$OUT/Pluck.app"

security unlock-keychain -p "$(cat "$DIR/keychain-password")" "$KC"

swift build -c release --disable-default-traits --arch arm64 --arch x86_64 --build-path .build-appstore
BIN="$(swift build -c release --disable-default-traits --arch arm64 --arch x86_64 --build-path .build-appstore --show-bin-path)/Pluck"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Pluck"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# The profile must allow iCloud sync, or the app is killed at launch for
# entitlements the profile doesn't grant.
if ! security cms -D -i "$DIR/Pluck_Mac_App_Store.provisionprofile" | grep -q "com.apple.developer.icloud-services"; then
  echo "The App Store profile has no iCloud. Regenerate it with iCloud (CloudKit) and Push (docs/ios-sync-setup.md)." >&2
  exit 1
fi
cp "$DIR/Pluck_Mac_App_Store.provisionprofile" "$APP/Contents/embedded.provisionprofile"
cp Resources/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :SUFeedURL" -c "Delete :SUPublicEDKey" "$APP/Contents/Info.plist"

if otool -L "$APP/Contents/MacOS/Pluck" | grep -qi sparkle; then echo "Sparkle is linked; the App Store build must not include it." >&2; exit 1; fi
lipo -info "$APP/Contents/MacOS/Pluck"

codesign --force --options runtime --timestamp --sign "$APP_ID" --keychain "$KC" \
  --entitlements Resources/Pluck-AppStore.entitlements "$APP"
codesign --verify --strict "$APP"
productbuild --component "$APP" /Applications --sign "$PKG_ID" --keychain "$KC" "$OUT/Pluck.pkg"
echo "Built $PWD/$OUT/Pluck.pkg"

if [[ "${1:-}" == "--upload" ]]; then
  APPLE_ENV="${APPLE_ENV:-$HOME/.flexarr-release/apple.env}"
  KEY_ID="$(sed -n 's/^ASC_KEY_ID=//p' "$APPLE_ENV")"
  ISSUER="$(sed -n 's/^ASC_ISSUER_ID=//p' "$APPLE_ENV")"
  xcrun altool --validate-app -f "$OUT/Pluck.pkg" -t macos --apiKey "$KEY_ID" --apiIssuer "$ISSUER"
  xcrun altool --upload-app -f "$OUT/Pluck.pkg" -t macos --apiKey "$KEY_ID" --apiIssuer "$ISSUER"
fi
