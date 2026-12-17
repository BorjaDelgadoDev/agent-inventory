#!/bin/sh
# Builds "Agent Inventory.app" (menu bar app) into ./build. Needs Xcode command line tools.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Agent Inventory.app"

cd "$ROOT/app"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/AgentInventory"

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
"$ICON/make-icon" "$ICON/AppIcon.iconset"
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" "$ICON/AppIcon.iconset"
[ -s "$APP/Contents/Resources/AppIcon.icns" ] || { echo "Error: AppIcon.icns was not written" >&2; exit 1; }

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Agent Inventory</string>
  <key>CFBundleIdentifier</key><string>dev.agent-inventory.app</string>
  <key>CFBundleExecutable</key><string>AgentInventory</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
