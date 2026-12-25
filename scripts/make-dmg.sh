#!/bin/sh
# Packs an app into a disk image with a link to /Applications, so the user drags it across.
# Usage: ./scripts/make-dmg.sh <path to the .app> <output .dmg>
set -eu

APP="${1:?app missing}"
DMG="${2:?dmg missing}"
[ -d "$APP" ] || { echo "Error: $APP is not a folder" >&2; exit 1; }
NAME="$(basename "$APP" .app)"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
# ditto keeps the signature and the bundle's metadata.
ditto "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
# hdiutil sometimes fails with "Resource busy" on CI runners: try again a few times.
tries=0
until hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"; do
  tries=$((tries + 1))
  [ "$tries" -lt 3 ] || { echo "Error: hdiutil could not create $DMG" >&2; exit 1; }
  sleep 5
done
echo "Created $DMG"
