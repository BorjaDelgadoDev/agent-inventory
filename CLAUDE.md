# Agent Inventory

A macOS menu bar app that shows what is installed for each coding agent: skills, agents, commands, plugins, hooks, MCP
servers, CLI tools, duplicated skills and changes since the previous scan.

## Architecture

Two pieces that only talk through JSON files:

- `inventory.py`: the scanner. It reads the configuration folders and writes `inventory.json`, `last.json` (ids of the
  last scan) and `changes.json` (last 30 changes).
- `app/`: a SwiftPM package (SwiftUI `MenuBarExtra`, macOS 13+). It runs `python3 -I inventory.py --out <dir>` on
  launch, every 30 minutes and when Scan is pressed, and reads the result.
  - `App.swift`: the menu bar scene.
  - `Store.swift`: runs the scanner, loads the JSON and notifies about changes.
  - `Model.swift`: the subset of `inventory.json` the app uses.
  - `ContentView.swift`: the panel's structure (header, Overview, Duplicates and Changes tabs, footer) and the
    scanning, error and no data states.
  - `OverviewView.swift`, `HostViews.swift` (an agent's detail and skill list) and `HistoryViews.swift` (Duplicates
    and Changes): the screens.
  - `ItemViews.swift`: lists of agents and subagents, commands, plugins, hooks, MCP servers and CLI tools.
  - `Language.swift`: interface language (`Tr`) and settings menu.
  - `AppIcon.swift`: the icon (two agents, a terminal and an inventory with a face), drawn in code. The panel header,
    the bundle icon and the menu bar use it; the menu bar shows only the inventory. `BuildVariant` says whether
    this is the release or the dev copy.
  - `Theme.swift`: shared colours and components, including `HostTile`. `Host` (in `Model.swift`) groups skill folders
    by agent.
  - `AgentBackdrop.swift`: the ground of an agent's screens, with its colours and its logo. `ContentView` puts it behind
    every route with a host; `cardFill` and the other values in `Theme.swift` make the cards on it translucent, or
    opaque if the user reduces transparency.
  - `Logos.swift`: what `HostTile` shows for an agent, `AgentIcons` and the SVG path reader.
- `scripts/build-app.sh`: compiles, assembles the app in `build/`, copies `inventory.py` into it, generates
  `AppIcon.icns` (compiling `scripts/make-icon.swift` with `AppIcon.swift`, `Theme.swift` and `Logos.swift`) and
  `Info.plist` (which holds the version), and signs ad hoc. `ARCHS="arm64 x86_64"` builds a universal binary, as
  releases and CI do. By default it builds the dev copy; `VARIANT=release` builds the real one (see below).
- `scripts/run-dev.sh`: builds the dev copy, closes the one running and opens it with `AGENT_INVENTORY_SCRIPT`
  pointing to the repo's `inventory.py`.
- `scripts/make-dmg.sh`: packs the app into a disk image with a link to `/Applications`.
- `scripts/make-cask.sh`: prints the Homebrew cask for a version and the SHA-256 of its zip.

The app keeps its data in `~/Library/Application Support/AgentInventory/`.

There are two copies of the app, so a developer can run the one they build next to the one they use:

| | Release | Dev |
| --- | --- | --- |
| Built by | `VARIANT=release build-app.sh` (releases, `install.sh`, CI) | `build-app.sh`, `run-dev.sh`, CI |
| Bundle | `build/Agent Inventory.app`, `dev.agent-inventory.app` | `build/Agent Inventory Dev.app`, `dev.agent-inventory.app.dev` |
| Data | `AgentInventory/` | `AgentInventory Dev/` |
| Looks | as always | "Agent Inventory Dev" in the header, DEV in the menu bar and the icon |

The app decides at run time from its bundle id (`BuildVariant` in `AppIcon.swift`): only `dev.agent-inventory.app` is
the release copy, so `swift run`, which has no bundle, is the dev one. The release id is also in `build-app.sh` and
in the cask's `uninstall quit`; change them together.

## Commands

```bash
./scripts/install.sh
```

```bash
./scripts/build-app.sh
```

```bash
/usr/bin/python3 -m unittest discover -s tests
```

```bash
swift build --package-path app
```

```bash
/usr/bin/python3 -I inventory.py --out build/scan
```

Without `--out`, the scanner writes next to the script (those files are in `.gitignore`).

`install.sh` compiles, copies the app to `~/Applications` and opens it. `tests/test_scanner.py` runs the scanner against
a fake `HOME` and checks that no secrets are written: a new data source needs its case there. CI
(`.github/workflows/ci.yml`) runs the tests, compiles and installs on every PR. There is no linter.

PRs go straight to `main`, there is no `develop`, and are squash merged.

`CHANGELOG.md` holds the release notes, written for the people who use the app. A PR that changes something they
notice adds its line under `## Unreleased`, in the same PR: a bold phrase saying what they gain, the PR number and
`thanks @…` for a contributor, then a sentence, all on one line (GitHub shows every line break of the release
notes). Internal changes (CI, refactors, contributor docs) add none.

A release is a `chore: release X.Y.Z` PR that renames `## Unreleased` to `## X.Y.Z` and leaves an empty
`## Unreleased` above it. Merging it publishes (`.github/workflows/release.yml`, on every push to `main`): the first
`## X.Y.Z` without its `vX.Y.Z` tag is released, and any other merge stops after that check. The workflow tests,
builds a universal app on `macos-26` (Xcode 26), creates the tag on that commit and publishes "Agent Inventory X.Y.Z"
with that section plus fixed requirements, install steps and the dmg's SHA-256. It attaches
`Agent-Inventory-X.Y.Z.dmg`, the same dmg as `Agent-Inventory.dmg` (the README's download link,
`releases/latest/download/Agent-Inventory.dmg`) and `Agent-Inventory-X.Y.Z.zip` for the cask, which it then writes
to `BorjaDelgadoDev/homebrew-tap` with the `TAP_TOKEN` secret; without it, it only warns. The version lives only in
the changelog and the tags: `build-app.sh` takes it from the last tag, or from `VERSION`.

The app is signed ad hoc, not notarized: macOS blocks the first launch of a downloaded copy until the user clicks Open
Anyway, and the README explains it. The cask must not remove the quarantine attribute to skip that step.

The app uses the copy of `inventory.py` inside the bundle: after changing the script, run `build-app.sh` again or start
the app with `AGENT_INVENTORY_SCRIPT` pointing to the one in the repo, as `run-dev.sh` does.

## Scanner rules

- **Read-only.** The only thing it runs is `<tool> --version`, on the fixed `TOOLS` list. It only writes to the output
  folder.
- **Store no secrets.** For MCP servers, only the name, type, target (program name or host) and number of environment
  variables; never arguments or values. From `settings.json`, only the names of the variables. For hooks, never the
  command, only its hash. URLs go through `safe_url()` and commands through `program_name()`. The README promises this.
- **Standard library only, in a single file.** It runs with `-I`, so it cannot import modules from its folder or
  packages the user installed.
- **Compatible with Python 3.9**, the one macOS ships in `/usr/bin/python3`.
- **Fault tolerant.** A missing folder or a broken JSON file must not abort the scan.

## Contract between scanner and app

- If a key that `Model.swift` reads changes, change both pieces in the same commit. A missing non-optional field makes
  the whole decoding fail: the app keeps the previous data, or none, and shows an error.
- The format of the ids from `ids()` (`Skill · host · name`, etc.) is what gets compared between scans. Changing it
  makes the next scan report everything as removed and added, unless saved ids are converted when they are read, as
  `english_id()` does with the Spanish words of the first versions.
- `last.json` also keeps `sources`: the skill folders, the `AGENT_MCP` and `AGENT_HOOKS` files, the `AGENT_AGENTS` folders, the projects
  the scanner has read, even if empty, and the names in `TOOLS`. What shows up in one that is not there (skills, agents, hooks and MCP servers of a
  project just opened, for example) goes to `found` in `changes.json`, not to `added`, and does not notify. The skills
  of a new plugin do go to `added`.

## Things that are not obvious

- `AGENT_SKILLS` in `inventory.py` says which skill folders each agent reads, in priority order, and what it does if two
  hold the same name. It comes from each agent's docs (December 2026); review it if an agent changes. Several read other
  agents' folders (`~/.claude/skills`, `.agents/skills`). Project folders (`<Agent> · projects`) are grouped under their
  agent in `Inventory.projectHost()`. Each agent's detail shows in "Also reads" what it takes from other folders (key
  `reads`). Grok Build also loads the agents in `.claude/agents` (`CLAUDE_AGENTS_READERS`); its docs say nothing about
  `CLAUDE.md`, commands, plugins or MCP servers of Claude Code.
- `AGENT_AGENTS` says which folders hold the agents defined for Grok Build (`Cursor`), Gemini CLI and OpenCode, from their
  docs (December 2026). OpenCode also reads subfolders and the `agents` key of its JSON. Claude Code's carry no `agent`
  key, and their ids do not change. The ones each tool ships with are not counted.
- `AGENT_MCP` says which files hold the MCP servers of the agents other than Claude Code. It comes from their docs
  (December 2026); Cursor's are now Grok Build's, with the same files. OpenCode 2 keeps them in `mcp.servers` but still
  loads the ones right under `mcp` (checked with `opencode debug config`): both places are read. Codex's (TOML) are not
  read.
- `AGENT_HOOKS` and `AGENT_HOOK_DIRS` say which files and folders hold the hooks of Grok Build (`Cursor`), its CLI
  (`~/.grok/hooks/*.json` and `<project>/.grok/hooks/*.json`) and Antigravity, from their docs (December 2026).
  Claude Code's rows carry no `agent` key. The Grok Build app also runs the ones in Claude Code's settings unless the
  user turns off third-party imports (`CLAUDE_HOOKS_READERS`); the app shows them in "Also reads", since the scanner
  does not read that setting.
- Antigravity CLI (`agy`) replaced Gemini CLI for personal Google accounts in June 2026. It is only added to the lists if
  `~/.gemini/antigravity-cli` exists, because it shares `.agents` with others and, without that folder, a project's
  agents would be listed as its own. Its paths come from the docs (December 2026); the ones for MCP servers, project
  agents and built-in skills (`builtin/skills`) were checked with version 1.5.32. Its guide says the agent's
  configuration chooses which built-in skills it mounts, so their count and tokens are a maximum.
- Antigravity also loads the skills that a `skills.json` names: `~/.gemini/config/skills.json` and each project's
  `.agents/skills.json` (antigravity.google/docs/customization-discovery, December 2026). The scanner files them under
  `Antigravity CLI (declared)` (and ` · projects`), which are not folders: the app shows them in "Also reads" under the
  folder they sit in, and `ids()` leaves out the ones already counted in another folder. The guide bundled with `agy`
  puts the global manifest below the built-in skills; the scanner follows the web docs, which put it above `~/.agents`.
- Which agents are installed is decided before running any `--version`: some tools create their folder (`~/.gemini`,
  `~/.codex`) on launch and would look installed because of the scan itself.
- An app opened from Finder, the Dock or as a login item does not inherit the terminal's environment (`open` run from the
  terminal does, according to `man open`):
  - `PATH` is the system minimum. That is why the scanner also searches `INSTALL_DIRS` (Homebrew, `~/.local/bin`, the
    Android SDK…). A tool installed in another folder (with `nvm`, for example) does not appear in the app until its
    folder is added there.
  - `AGENT_INVENTORY_PROJECTS` and `AGENT_INVENTORY_SCRIPT` do not arrive. To use them, start the app from the terminal.
    Projects do not depend on it: the scanner also takes the folders listed under `projects` in `~/.claude.json` (without
    worktrees or the home folder, which would count skills twice).
- Grok Build keeps its skills in `~/.cursor`, the same folder as Cursor. The scanner files them under `Cursor` so the ids
  do not change; `displayName(of:)` in `Model.swift` decides the name shown in Overview from the installed app.
- Cursor CLI (`cursor-agent`) shares `~/.cursor` with Grok Build, so the scanner adds no rows for it: the app builds its
  host from the ones filed under `Cursor` (`Inventory.cursorCLI`). Unlike the app, it loads no agents from the home
  folder (Grok Build's docs, which call it the legacy CLI). Those docs do not list the rest: it was checked with
  version 2026.12.29: `cursor-agent acp` announces the skills it loads. It skips Claude Code's hooks without a `matcher`,
  which the count includes.
- Grok Build CLI (`grok`) is another product than the Grok Build app: its files are in `~/.grok`, and its rows are filed
  under its own name. What it reads comes from the guide it installs in `~/.grok/docs/user-guide` and was checked with
  `grok inspect --json` (version 2.0.31), which lists what it loads in a folder and is the way to review it. It loads
  the plugins turned on in Claude Code (`borrowedPlugins(of:)`, by the `plugin` key of their rows) and `~/.claude/settings.local.json`, but not
  `.codex/skills`, nor `.cursor/hooks.json` unless `cursor_hook_entries` is on. Its MCP servers are in `config.toml`, not
  read (Python 3.9 has no TOML parser): the card says so. It loads a server name once per session, whatever the file or
  plugin (case matters), and `mcpCount(of:)` counts it so; "Also reads" shows what each file holds. `GROK_HOME` is not
  followed.
- Cursor CLI switches itself to Grok Build CLI in the background, and Grok's installer also creates `agent` and
  `cursor-agent`. `tool_path()` looks at where each command leads, and at `~/.cursor/grok-switch.json`, to say which one
  is installed. A folder whose program is not installed is a leftover (`Host.isLeftover`): Search shows its skills, the
  overview does not list it.
- OpenCode and Grok Build may be installed only as an app, with no command in `PATH`: they are detected through `APPS` and
  their version comes from `Info.plist`.
- `HostTile` picks, in this order: the icon of the agent's desktop app if it is installed (`AgentIcons.appNames`, read
  with `NSWorkspace`, nothing copied, so it follows the app's updates; the lookup is cached for a minute), its logo
  as a vector and its initials. Most vector logos are in `AgentIcons.markData` (LobeHub Icons, MIT). The two that keep
  their own colours live apart: Antigravity in `AgentIcons.antigravity` (blurred patches of colour) and Gemini CLI
  in `GeminiCLITile` (a gradient). The logos belong to their owners. Claude Code uses the Claude app's icon. A new
  agent needs its logo added to `markData`, from the owner's own kit if LobeHub lacks it, and its
  two colours to `AgentBackdrop.colors(for:)`: keep them dark enough for `Theme.secondary` to reach 4.5:1 on top.
- Building needs Xcode: with the macOS 27 SDK, `@State` is a macro and its plugin (`libSwiftUIMacros`) only ships with
  Xcode, so the command line tools alone fail. `install.sh` checks it. Homebrew can't build it from source either: the
  plugin fails inside its sandbox, so the cask downloads the release's zip.
- `inventory.json` holds local paths, project names and descriptions of skills and agents. Do not commit it or paste it in
  issues or PRs.

## Docs and texts

- Besides the README: `CONTRIBUTING.md` (set up, scanner rules, adding an agent), `SECURITY.md` (private reporting),
  `.github/pull_request_template.md` and the issue forms in `.github/ISSUE_TEMPLATE/`. Adding an agent also means
  updating its logo in `Logos.swift`, the README table (both languages) and the agent list in `bug_report.yml`.
- A single `README.md` with both languages in `<details>` blocks (English open, Spanish folded); update them together. The
  repo's About is in English.
- The README images (`docs/images/`) show invented data, in English (`-en`) and Spanish (`-es`). Never use screenshots of
  a real machine: they show project names.
- Code, comments, commits, this file and the scanner's output are in English. The app translates the scanner's fixed values
  (`user`, `inherit`…) only when showing them, with `Tr.value()`.
- The interface is in English and Spanish: each visible text is a `tr("English", "Español")` pair, with
  `@Environment(\.tr)` in views and `Tr.current` outside them. A new text without its pair stays in English even if the
  user picks Spanish. Descriptions and names are not translated.
