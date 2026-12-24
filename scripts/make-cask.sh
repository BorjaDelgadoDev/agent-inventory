#!/bin/sh
# Prints the Homebrew cask for a release. The release workflow writes it to the tap repository.
# Usage: ./scripts/make-cask.sh <version> <sha256 of the zip>    CASK_URL overrides the download, for local tests.
set -eu
VERSION="${1:?version missing}"
SHA="${2:?sha256 missing}"
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Error: invalid version: $VERSION" >&2; exit 1; }
echo "$SHA" | grep -Eq '^[0-9a-f]{64}$' || { echo "Error: invalid sha256: $SHA" >&2; exit 1; }
REPO="https://github.com/BorjaDelgadoDev/agent-inventory"
# Homebrew fills in #{version}. Its braces can't go inside ${...}, so the default is set apart.
URL="$REPO/releases/download/v#{version}/Agent-Inventory-#{version}.zip"
URL="${CASK_URL:-$URL}"

cat <<CASK
cask "agent-inventory" do
  version "$VERSION"
  sha256 "$SHA"

  url "$URL"
  name "Agent Inventory"
  desc "Menu bar app that lists what each coding agent loads"
  homepage "$REPO"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :ventura

  app "Agent Inventory.app"

  uninstall quit: "dev.agent-inventory.app"

  zap trash: [
    "~/Library/Application Support/AgentInventory",
    "~/Library/Preferences/dev.agent-inventory.app.plist",
  ]

  caveats <<~EOS
    Agent Inventory is not notarized by Apple, so macOS blocks its first launch.
    Open it once, then go to System Settings > Privacy & Security and click Open Anyway.

    The scanner needs Python 3 from the Xcode command line tools:
      xcode-select --install
  EOS
end
CASK
