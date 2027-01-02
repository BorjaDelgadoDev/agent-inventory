# Contributing

Thanks for helping! Bug reports, ideas and pull requests are all welcome.

## Issues

Use one of the [templates](https://github.com/BorjaDelgadoDev/agent-inventory/issues/new/choose). Never paste
`inventory.json`, `last.json` or `changes.json`: they hold local paths and project names. Report security problems in
private, as [SECURITY.md](SECURITY.md) explains.

For a large change, open an issue first so we can agree on it before you spend time on the code.

## Set up

You need macOS 13 or later and Xcode (with the macOS 27 SDK the command line tools can't build SwiftUI's macros). There is nothing else to install.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
```

| To do this | Run |
| --- | --- |
| Run the tests | `/usr/bin/python3 -m unittest discover -s tests` |
| Compile the app | `swift build --package-path app` |
| Build the dev copy and open it | `./scripts/run-dev.sh` |
| Run only the scanner | `/usr/bin/python3 -I inventory.py --out build/scan` |

`run-dev.sh` builds "Agent Inventory Dev", closes the copy already open and opens the new one. It has DEV in the
menu bar and keeps its data in `~/Library/Application Support/AgentInventory Dev/`, so it runs next to the app you
use without touching its data. It also runs the repo's `inventory.py` instead of the bundled copy, so a change to the
scanner shows up when you press Scan, without building again. `install.sh` builds and installs the real app instead.

## How it fits together

`inventory.py` scans the machine and writes JSON files. The SwiftUI app in `app/` runs it and shows the result.
[CLAUDE.md](CLAUDE.md) describes each file and the details that are easy to miss. It is written for coding agents, but
useful for people too.

## Rules the scanner must keep

The README promises these to users, so a pull request that breaks one cannot be merged:

- **Read-only.** It only runs `<tool> --version`, on the fixed `TOOLS` list, and only writes to its output folder.
- **No secrets.** Never store arguments, values of variables or hook commands. A new data source needs its case in
  `tests/test_scanner.py` to prove it.
- **Standard library only**, in one file, compatible with Python 3.9.
- **Fault tolerant.** A missing folder or a broken file must not stop the scan.

## Adding an agent

Most of it is data at the top of `inventory.py`:

- `SKILL_HOSTS` and `PROJECT_SKILL_DIRS`: its skill folders, global and inside a project.
- `AGENT_SKILLS`: the folders it reads, in priority order, and what it does with two skills of the same name.
- `AGENT_MCP` and `AGENT_AGENTS`: its MCP server files and agent folders.

And a few places outside the data tables:

- `TOOLS` and `APPS`: so its command or app is detected and its version is shown.
- `AgentIcons` in `app/Sources/AgentInventory/Logos.swift`: its logo in `markData` (from the owner's own kit if
  [LobeHub Icons](https://github.com/lobehub/lobe-icons) lacks it) and, if it has a desktop app, `appNames`. Without a
  logo the app shows its initials.
- `AgentBackdrop.colors(for:)` in `AgentBackdrop.swift`: two colours of its brand for the background of its screens,
  dark enough for the grey text (`Theme.secondary`) to keep a 4.5:1 contrast on top.
- The README table, in English and Spanish, and the agent list in `.github/ISSUE_TEMPLATE/bug_report.yml`.

Take the paths from the agent's own documentation and link to it in the pull request.

## Pull requests

- Branch from `main` and keep each pull request to one purpose.
- Write the title as a [Conventional Commit](https://www.conventionalcommits.org), such as `feat: add support for X`.
  Pull requests are squash merged.
- If people who use the app will notice the change, add a line under `## Unreleased` in [CHANGELOG.md](CHANGELOG.md):
  a bold phrase saying what they gain, then a sentence. It becomes the release notes.
- Write code and comments in English. Text people see in the app needs both languages: `tr("English", "Español")`. If
  you don't speak Spanish, say so and we will add it.
- If what the user sees changes, update the README and add a screenshot without real project names. The README has
  English and Spanish in the same file: change both together.
- CI runs the tests and builds the app on every pull request.
