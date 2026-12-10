#!/bin/sh
# Builds AgentInventory.app (menu bar app) into ./build. Needs Xcode command line tools.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/AgentInventory.app"

cd "$ROOT/app"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/AgentInventory"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AgentInventory"
cp "$ROOT/inventory.py" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>AgentInventory</string>
  <key>CFBundleIdentifier</key><string>dev.agent-inventory.app</string>
  <key>CFBundleExecutable</key><string>AgentInventory</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
