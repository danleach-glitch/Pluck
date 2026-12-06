#!/bin/zsh
# Build Pluck for iOS and install it straight onto a paired iPhone or iPad,
# over Wi-Fi or a cable, without TestFlight. The phone must be unlocked.
#
#   scripts/ios-device.sh [device-udid]
#
# Development-signed, but synced against the real (Production) iCloud
# database, so it shares history with the App Store Mac app. The build number
# is the time, like TestFlight's: a lower one leaves the TestFlight copy in place.
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE="${1:-00008150-001623613E02401C}"   # Dan's iPhone
APPLE_ENV="${APPLE_ENV:-$HOME/.flexarr-release/apple.env}"
DD="${DD:-$(mktemp -d)}"
trap 'rm -rf "$DD"' EXIT

set -a; source "$APPLE_ENV"; set +a
(cd iOS && xcodegen -q)

echo "==> Building for $DEVICE"
xcodebuild -project iOS/PluckiOS.xcodeproj -scheme PluckiOS -configuration Debug \
  -destination "id=$DEVICE" -destination-timeout 120 -derivedDataPath "$DD" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  PLUCK_CLOUDKIT_ENVIRONMENT=Production CURRENT_PROJECT_VERSION="$(date -u +%Y%m%d%H%M)" build -quiet

echo "==> Installing"
xcrun devicectl device install app --device "$DEVICE" "$DD/Build/Products/Debug-iphoneos/Pluck.app" -q
xcrun devicectl device info apps --device "$DEVICE" --bundle-id com.danleach.Pluck | tail -1
xcrun devicectl device process launch --device "$DEVICE" com.danleach.Pluck -q || echo "Installed; unlock the phone to open it."
echo "==> Done"
