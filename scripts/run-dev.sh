#!/bin/sh
# Builds the dev copy, closes the one already running and opens the new one. It runs the repo's inventory.py, so
# a change to the scanner shows up on the next scan without building again.
# Without closing it first, open would only bring the old process to the front.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Agent Inventory Dev.app"

"$ROOT/scripts/build-app.sh"
pkill -f "$APP/Contents/MacOS/AgentInventory" 2>/dev/null && sleep 1 || true
open --env AGENT_INVENTORY_SCRIPT="$ROOT/inventory.py" "$APP"
echo "Opened $APP"
