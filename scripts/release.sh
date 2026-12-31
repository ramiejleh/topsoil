#!/usr/bin/env bash
# Builds build/Topsoil-<version>.dmg, signed and notarized by Apple. It publishes nothing.
# Needs a Developer ID Application certificate and an App Store Connect API key:
#   ASC_KEY_PATH      AuthKey_<key id>.p8, by default the one in ~/.secrets
#   ASC_ISSUER_ID     by default read from ~/.secrets/asc-issuer-id
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -z "$(git status --porcelain)" ]] || { echo "Commit first: a release is made from a commit." >&2; exit 1; }
KEY="${ASC_KEY_PATH:-$(ls ~/.secrets/AuthKey_*.p8 | head -1)}"
ISSUER="${ASC_ISSUER_ID:-$(cat ~/.secrets/asc-issuer-id)}"
KEY_ID="$(basename "$KEY" .p8)"
notarize() {
  local answer
  answer="$(xcrun notarytool submit "$1" --key "$KEY" --key-id "${KEY_ID#AuthKey_}" --issuer "$ISSUER" --wait --timeout 30m)"
  echo "$answer"
  grep -q "status: Accepted" <<< "$answer"
}
APP="build/$(cat VERSION)/Topsoil.app"
DMG="build/Topsoil-$(cat VERSION).dmg"
scripts/install.sh --release
codesign --verify --deep --strict "$APP"

# The app gets its own ticket before it goes into the disk image, so it also opens without a connection.
ditto -c -k --keepParent "$APP" build/notarize.zip
notarize build/notarize.zip
xcrun stapler staple "$APP"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Topsoil.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Topsoil -srcfolder "$STAGE" -format UDZO "$DMG"
codesign --timestamp -s "$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application.*\)/\1/p')" "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

spctl --assess --type execute -vv "$APP"
spctl --assess --type open --context context:primary-signature -vv "$DMG"
shasum -a 256 "$DMG"
