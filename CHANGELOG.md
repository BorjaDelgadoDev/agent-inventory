# Changelog

What changes for the people who use Agent Inventory, newest first. Each pull request that changes something they
notice adds its line under Unreleased. The `chore: release X.Y.Z` pull request renames Unreleased to `## X.Y.Z`, and
merging it publishes the release with that section as its notes.

## Unreleased

- **Each agent's screens now wear its colours** (#18): open an agent and its logo and colours show softly behind its cards and lists. With Reduce transparency turned on in macOS, the background stays plain.
- **OpenCLI shows up in your CLI tools** (#17): if you have the `opencli` command installed, you see its version with the other tools found on your Mac.
- **Grok Build CLI and Cursor CLI have their own entries** (#16): each command appears apart from the Grok Build app, with its version and the skills, agents, MCP servers and hooks it loads. If Cursor CLI switches itself to Grok, its entry changes with it. The servers in `~/.grok/config.toml` are not read yet.
- **See the hooks of Grok Build and Antigravity CLI too**: each agent has a card with its hooks, global and per project, and says when Grok Build also runs the ones in Claude Code's settings.
- **Antigravity CLI now shows the skills from your `skills.json`** (#14): the folders it names, global or in a project, appear under "Also reads" and count towards its tokens.
- **See how much each agent can use at a glance** (#14): its skills, agents and MCP cards, and its row in Overview, now show the total, including what it reads from other folders, followed by what loads in every session and what only loads in projects.
- **A broken or hostile project can no longer leave a scan running forever** (#13): a crafted configuration file in a cloned project could hang the scanner or use up your Mac's memory. The known cases are fixed, and the app stops any scan that takes over 5 minutes and tells you in the panel.

## 0.1.0

**See what each coding agent loads, from your menu bar.** The first release you can download.

- **All your agents in one list:** Claude Code, Grok Build, Gemini CLI, Antigravity CLI, OpenCode, Codex and more, each with its icon and the skills, MCP servers and estimated tokens it loads.
- **See what fills your context:** the skills and MCP servers each agent loads in every session, and for Claude Code, how close its skill descriptions are to the budget where they start being cut.
- **Find out which copy wins:** when a skill exists twice, Duplicates says which copy each agent uses, and warns you when two agents use copies that differ.
- **Notice every change:** each scan is compared with the previous one, with a notification when something is added or removed and a timeline of the last 30 changes.
- **Tells you when Python is missing** (#10): on a Mac without the Xcode command line tools, the panel says how to install them.
- **Its version at the bottom of the panel** (#10): next to Quit, so you can tell which one you have when you report a bug.
- **Read-only and local:** it never changes your configuration, stores no secrets and makes no network requests.
- **Download it, or install it with Homebrew:** a disk image for Apple silicon and Intel Macs, and `brew install --cask borjadelgadodev/tap/agent-inventory`.
