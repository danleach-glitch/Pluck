#!/bin/zsh
# Builds, notarizes and publishes a Pluck release, then prints the Homebrew cask.
#
# Notarization uses an App Store Connect API key, from the environment or from an
# env file (default ~/.pluck-release/apple.env) with these lines:
#   ASC_KEY_ID=…  ASC_ISSUER_ID=…  ASC_KEY_PATH=/path/to/AuthKey_….p8
# Without a key it falls back to a notarytool Keychain profile (NOTARY_PROFILE,
# default pluck-notary).
#
# Usage: scripts/release.sh            (version comes from Resources/Info.plist)
set -euo pipefail
cd "$(dirname "$0")/.."

APPLE_ENV="${APPLE_ENV:-$HOME/.pluck-release/apple.env}"
if [[ -z "${ASC_KEY_ID:-}" && -f "$APPLE_ENV" ]]; then
  for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH; do
    export "$name=$(sed -n "s/^$name=//p" "$APPLE_ENV")"
  done
fi
if [[ -n "${ASC_KEY_ID:-}" ]]; then
  NOTARY_AUTH=(--key "${ASC_KEY_PATH/#\~/$HOME}" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
else
  NOTARY_AUTH=(--keychain-profile "${NOTARY_PROFILE:-pluck-notary}")
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
ZIP="dist/Pluck-$VERSION.zip"

git diff --quiet && git diff --cached --quiet || { echo "Commit your changes first." >&2; exit 1; }
gh release view "$TAG" >/dev/null 2>&1 && { echo "Release $TAG already exists. Bump the version in Resources/Info.plist." >&2; exit 1; }

swift test
./build-app.sh
codesign --verify --strict --deep dist/Pluck.app
[[ "$(codesign -dvv dist/Pluck.app 2>&1)" == *"Authority=Developer ID Application"* ]] \
  || { echo "Not signed with a Developer ID certificate; can't notarize." >&2; exit 1; }

echo "Notarizing…"
rm -f "$ZIP"
ditto -c -k --keepParent dist/Pluck.app "$ZIP"
xcrun notarytool submit "$ZIP" "${NOTARY_AUTH[@]}" --wait --timeout 30m
xcrun stapler staple dist/Pluck.app
spctl -a -vv dist/Pluck.app

# Re-zip so the download carries the stapled ticket.
rm -f "$ZIP"
ditto -c -k --keepParent dist/Pluck.app "$ZIP"
SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"

gh release create "$TAG" "$ZIP" --title "Pluck $VERSION" --generate-notes

cat <<CASK

Release $TAG published. Homebrew cask (Casks/pluck.rb in the tap repo):

cask "pluck" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/danleach-glitch/Pluck/releases/download/v#{version}/Pluck-#{version}.zip"
  name "Pluck"
  desc "Copies any text you select and keeps an encrypted clipboard history"
  homepage "https://github.com/danleach-glitch/Pluck"

  depends_on macos: ">= :sequoia"

  app "Pluck.app"

  zap trash: [
    "~/Library/Application Support/Pluck",
    "~/Library/Preferences/com.danleach.Pluck.plist",
  ]
end
CASK
