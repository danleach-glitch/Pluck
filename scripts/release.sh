#!/bin/zsh
# Builds, notarizes and publishes a Pluck release, then prints the Homebrew cask.
#
# Notarization uses an App Store Connect API key, from the environment or from an
# env file (default ~/.pluck-release/apple.env) with these lines:
#   ASC_KEY_ID=…  ASC_ISSUER_ID=…  ASC_KEY_PATH=/path/to/AuthKey_….p8
# Without a key it falls back to a notarytool Keychain profile (NOTARY_PROFILE,
# default pluck-notary).
#
# Sparkle updates are signed with the Ed25519 key in ~/.pluck-release/sparkle_ed25519
# (SPARKLE_KEY to override). Its public half is SUPublicEDKey in Info.plist.
#
# Usage: scripts/release.sh "What changed, one or two sentences"
#   The version comes from Resources/Info.plist. Afterwards appcast.xml is pushed
#   (so installed copies see the update) and the Homebrew tap's cask is updated.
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
NOTES="${1:?Give release notes as the first argument}"
SPARKLE_KEY="${SPARKLE_KEY:-$HOME/.pluck-release/sparkle_ed25519}"
[[ -f "$SPARKLE_KEY" ]] || { echo "No Sparkle signing key at $SPARKLE_KEY" >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Resources/Info.plist)"
TAG="v$VERSION"
ZIP="dist/Pluck-$VERSION.zip"

grep -q "^## \[$VERSION\]" CHANGELOG.md || { echo "Add a '## [$VERSION]' section to CHANGELOG.md first." >&2; exit 1; }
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

SIZE="$(stat -f %z "$ZIP")"
SIGNATURE="$(swift tools/sign-update.swift sign "$SPARKLE_KEY" "$ZIP")"

gh release create "$TAG" "$ZIP" --title "Pluck $VERSION" --notes "$NOTES"

# Appcast: newest item first, after the marker line.
ESCAPED_NOTES="$(print -r -- "$NOTES" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')"
ITEM="$(cat <<XML
    <item>
      <title>Pluck $VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/danleach-glitch/Pluck/releases/tag/$TAG</sparkle:fullReleaseNotesLink>
      <description><![CDATA[<p>$ESCAPED_NOTES</p>]]></description>
      <enclosure url="https://github.com/danleach-glitch/Pluck/releases/download/$TAG/Pluck-$VERSION.zip"
                 length="$SIZE" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
    </item>
XML
)"
python3 - "$ITEM" <<'PY'
import sys
p = "appcast.xml"
s = open(p).read()
marker = "<!-- items: newest first -->"
assert marker in s
open(p, "w").write(s.replace(marker, marker + "\n" + sys.argv[1], 1))
PY
xmllint --noout appcast.xml
git add appcast.xml
git commit -qm "Appcast: Pluck $VERSION"
git push -q

# Homebrew tap.
TAP="$(mktemp -d)"
gh repo clone danleach-glitch/homebrew-tap "$TAP" -- -q
cat > "$TAP/Casks/pluck.rb" <<CASK
cask "pluck" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/danleach-glitch/Pluck/releases/download/v#{version}/Pluck-#{version}.zip"
  name "Pluck"
  desc "Copies any text you select and keeps an encrypted clipboard history"
  homepage "https://github.com/danleach-glitch/Pluck"

  auto_updates true
  depends_on macos: ">= :sequoia"

  app "Pluck.app"

  zap trash: [
    "~/Library/Application Support/Pluck",
    "~/Library/Caches/com.danleach.Pluck",
    "~/Library/HTTPStorages/com.danleach.Pluck",
    "~/Library/Preferences/com.danleach.Pluck.plist",
  ]
end
CASK
git -C "$TAP" -c user.name="$(git config user.name)" -c user.email="$(git config user.email)" commit -qam "pluck $VERSION"
git -C "$TAP" push -q
rm -rf "$TAP"

echo "Released Pluck $VERSION: GitHub release, appcast and Homebrew cask are updated."
