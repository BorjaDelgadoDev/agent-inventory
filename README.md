# Agent Inventory

[Español](README.es.md)

A macOS menu bar app that shows what you have installed for your coding agents, so you always know what you have.

It scans your machine and lists:

- **Skills** per agent (Claude Code, Cursor, Gemini CLI, OpenCode, Codex, Copilot, Junie), with an estimate of the tokens their descriptions use.
- **Agents and subagents**, **slash commands** and **plugins** for Claude Code, including project-level ones.
- **Hooks** and **MCP servers**.
- **Duplicated skills** (same name in several places, and whether the content differs).
- **CLI tools** and apps found on the machine.
- **Changes** since the previous scan, with a notification when something is added or removed.

## Install

Requires macOS 13+, Xcode command line tools and Python 3.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

The script builds the app on your Mac, copies it to `~/Applications` and opens it. To update, run `git pull` and the script again. The app is signed ad hoc, not notarized by Apple, which is why it is built locally.

## Usage

Click the icon in the menu bar. It shows the number of Claude Code skills; the panel has **Summary**, **Duplicates** and **Changes**. The app rescans every 30 minutes, or when you press **Refresh**.

## Privacy

Everything runs locally and read-only. The scanner only runs `<tool> --version` on a fixed list of tools. For MCP servers it never stores arguments or environment values, only the server name, type, target (program name or host) and how many variables it has. Hook commands are not stored, only a fingerprint to detect changes, and credentials are removed from URLs. Data is saved in `~/Library/Application Support/AgentInventory/`.

## Configuration

- `AGENT_INVENTORY_PROJECTS`: `:`-separated folders whose subfolders are your projects (default: `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code`, `~/src`).
- `AGENT_INVENTORY_SCRIPT`: use another scanner script instead of the bundled one.

An app opened from Finder does not see the variables set in your shell; start it from the terminal to use them. CLI tools are looked up in your `PATH` and in the usual install folders (Homebrew, `~/.local/bin`, Cargo, Go, the Android SDK and a few more).

You can also run the scanner alone: `python3 inventory.py --out some/folder` writes `inventory.json`.

## Contributing

Open a pull request against `main`. To run the tests: `python3 -m unittest discover -s tests`.

## License

MIT
