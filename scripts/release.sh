#!/bin/zsh
# Builds, notarizes and publishes a Pluck release, then prints the Homebrew cask.
#
# One-time setup: store notarization credentials in the Keychain as a profile:
#   xcrun notarytool store-credentials pluck-notary \
#     --apple-id <apple-id> --team-id KZRA8PTJ5Z --password <app-specific-password>
#
# Usage: scripts/release.sh            (version comes from Resources/Info.plist)
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${NOTARY_PROFILE:-pluck-notary}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
ZIP="dist/Pluck-$VERSION.zip"

git diff --quiet && git diff --cached --quiet || { echo "Commit your changes first." >&2; exit 1; }
gh release view "$TAG" >/dev/null 2>&1 && { echo "Release $TAG already exists. Bump the version in Resources/Info.plist." >&2; exit 1; }

swift test
./build-app.sh
codesign --verify --strict --deep dist/Pluck.app
codesign -dv dist/Pluck.app 2>&1 | grep -q "Authority=Developer ID Application" \
  || { echo "Not signed with a Developer ID certificate; can't notarize." >&2; exit 1; }

echo "Notarizing…"
rm -f "$ZIP"
ditto -c -k --keepParent dist/Pluck.app "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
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
