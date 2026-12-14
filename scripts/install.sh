#!/bin/sh
# Builds Agent Inventory on this Mac, copies it to ~/Applications and opens it.
# Usage: ./scripts/install.sh [--no-open]    INSTALL_DIR overrides the destination.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST_DIR="${INSTALL_DIR:-$HOME/Applications}"
DEST="$DEST_DIR/AgentInventory.app"

fail() { echo "Error: $1" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || fail "Agent Inventory only runs on macOS."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || fail "macOS 13 or newer is required."
xcode-select -p >/dev/null 2>&1 || fail "Xcode command line tools are missing. Run: xcode-select --install"
command -v swift >/dev/null 2>&1 || fail "swift not found. Run: xcode-select --install"
/usr/bin/env python3 -c '' >/dev/null 2>&1 || fail "python3 not found. Run: xcode-select --install"

"$ROOT/scripts/build-app.sh"

# Close the copy being replaced and one opened from build/, or two icons would stay in the menu bar.
for app in "$DEST" "$ROOT/build/AgentInventory.app"; do
  pkill -f "$app/Contents/MacOS/AgentInventory" 2>/dev/null && sleep 1 || true
done
mkdir -p "$DEST_DIR"
rm -rf "$DEST"
cp -R "$ROOT/build/AgentInventory.app" "$DEST"
echo "Installed in $DEST"

[ "${1:-}" = "--no-open" ] || open "$DEST"
