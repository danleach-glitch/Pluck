#!/bin/zsh
# Builds Pluck for iPhone and iPad, signs it for the App Store and uploads it
# to TestFlight.
#
# Needs, in ~/.pluck-release/appstore (APPSTORE_DIR to override):
#   pluck-signing.keychain-db + keychain-password   with the Apple Distribution certificate
# the "Pluck iOS App Store", "Pluck Share iOS App Store" and "Pluck Keyboard iOS App Store"
# profiles installed in ~/Library/Developer/Xcode/UserData/Provisioning Profiles, and an
# App Store Connect API key in ~/.flexarr-release/apple.env (APPLE_ENV to override).
#
# Usage: scripts/ios-testflight.sh [--no-upload]
set -euo pipefail
cd "$(dirname "$0")/.."

DIR="${APPSTORE_DIR:-$HOME/.pluck-release/appstore}"
KC="$DIR/pluck-signing.keychain-db"
APPLE_ENV="${APPLE_ENV:-$HOME/.flexarr-release/apple.env}"
OUT="dist-ios"
DD="$(mktemp -d)"
ARCHIVE="$DD/Pluck.xcarchive"

# xcodebuild finds signing identities in the keychain search list: add Pluck's
# keychain for the build and put the list back however the script ends.
OLD_KEYCHAINS=("${(@f)$(security list-keychains -d user | tr -d ' "')}")
cleanup() { security list-keychains -d user -s "${OLD_KEYCHAINS[@]}"; rm -rf "$DD"; }
trap cleanup EXIT
security unlock-keychain -p "$(cat "$DIR/keychain-password")" "$KC"
security list-keychains -d user -s "$KC" "${OLD_KEYCHAINS[@]}"

# Every upload needs a higher build number: the time, to the minute.
BUILD="$(date -u +%Y%m%d%H%M)"

(cd iOS && xcodegen -q)
cat > "$DD/signing.xcconfig" <<XC
CODE_SIGN_STYLE = Manual
DEVELOPMENT_TEAM = KZRA8PTJ5Z
CODE_SIGN_IDENTITY = Apple Distribution
PROFILE_PluckiOS = Pluck iOS App Store
PROFILE_PluckShare = Pluck Share iOS App Store
PROFILE_PluckKeyboard = Pluck Keyboard iOS App Store
PROVISIONING_PROFILE_SPECIFIER = \$(PROFILE_\$(TARGET_NAME))
XC

echo "==> Archiving build $BUILD"
xcodebuild -project iOS/PluckiOS.xcodeproj -scheme PluckiOS -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -derivedDataPath "$DD/dd" \
  -xcconfig "$DD/signing.xcconfig" CURRENT_PROJECT_VERSION="$BUILD" archive -quiet

cat > "$DD/ExportOptions.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>KZRA8PTJ5Z</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict>
    <key>com.danleach.Pluck</key><string>Pluck iOS App Store</string>
    <key>com.danleach.Pluck.Share</key><string>Pluck Share iOS App Store</string>
    <key>com.danleach.Pluck.Keyboard</key><string>Pluck Keyboard iOS App Store</string>
  </dict>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PL

rm -rf "$OUT" && mkdir -p "$OUT"
echo "==> Signing for the App Store"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$DD/ExportOptions.plist" -exportPath "$OUT" -quiet
IPA="$(ls "$OUT"/*.ipa)"
echo "Built $PWD/$IPA"

if [[ "${1:-}" != "--no-upload" ]]; then
  KEY_ID="$(sed -n 's/^ASC_KEY_ID=//p' "$APPLE_ENV")"
  ISSUER="$(sed -n 's/^ASC_ISSUER_ID=//p' "$APPLE_ENV")"
  echo "==> Uploading to App Store Connect"
  xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER"
  echo "Build $BUILD is on its way to TestFlight; Apple usually takes 10 to 30 minutes to process it."
fi
