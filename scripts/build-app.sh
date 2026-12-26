#!/bin/sh
# Builds the menu bar app into ./build. Needs Xcode: with the macOS 27 SDK the command line tools lack the plugin
# for SwiftUI's macros.
# By default it builds the dev copy, "Agent Inventory Dev.app": another bundle id, data folder and a DEV mark, so it
# runs next to the installed app without touching its data. VARIANT=release builds "Agent Inventory.app", as
# releases and install.sh do.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
case "${VARIANT:-dev}" in
  dev) NAME="Agent Inventory Dev"; BUNDLE_ID="dev.agent-inventory.app.dev"; ICON_FLAGS="--dev" ;;
  # The id must match BuildVariant.releaseID in AppIcon.swift.
  release) NAME="Agent Inventory"; BUNDLE_ID="dev.agent-inventory.app"; ICON_FLAGS="" ;;
  *) echo "Error: VARIANT must be dev or release, not: $VARIANT" >&2; exit 1 ;;
esac
APP="$ROOT/build/$NAME.app"

# The version is the last release tag (v1.2.3). VERSION overrides it; a copy without tags gets 0.0.0.
if [ -z "${VERSION:-}" ]; then
  TAG="$(git -C "$ROOT" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
  VERSION="${TAG#v}"
fi
VERSION="${VERSION:-0.0.0}"
# It ends up in Info.plist, where macOS expects three numbers.
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Error: invalid version: $VERSION" >&2; exit 1; }

# ARCHS="arm64 x86_64" builds a universal binary, as releases do. Empty builds for this Mac only.
ARCH_FLAGS=""
for arch in ${ARCHS:-}; do ARCH_FLAGS="$ARCH_FLAGS --arch $arch"; done
cd "$ROOT/app"
# shellcheck disable=SC2086 # ARCH_FLAGS holds several words.
swift build -c release $ARCH_FLAGS
BIN="$(swift build -c release $ARCH_FLAGS --show-bin-path)/AgentInventory"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AgentInventory"
cp "$ROOT/inventory.py" "$APP/Contents/Resources/"

# The icon is drawn in code: the app's own drawing plus a small program that writes the PNGs.
ICON="$ROOT/build/icon"
rm -rf "$ICON"
mkdir -p "$ICON"
swiftc -parse-as-library -o "$ICON/make-icon" "$ROOT/scripts/make-icon.swift" \
  "$ROOT/app/Sources/AgentInventory/AppIcon.swift" "$ROOT/app/Sources/AgentInventory/Theme.swift" \
  "$ROOT/app/Sources/AgentInventory/Logos.swift"
# shellcheck disable=SC2086 # ICON_FLAGS is empty or one word.
"$ICON/make-icon" "$ICON/AppIcon.iconset" $ICON_FLAGS
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$ICON/AppIcon.iconset"
[ -s "$APP/Contents/Resources/AppIcon.icns" ] || { echo "Error: AppIcon.icns was not written" >&2; exit 1; }

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>AgentInventory</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP ($VERSION)"
