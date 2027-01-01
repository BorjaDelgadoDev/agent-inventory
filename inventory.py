#!/usr/bin/env python3
"""Scans this machine and writes inventory.json with what is installed for each coding agent.

Usage: python3 inventory.py [--out DIR]
--out writes the generated files to DIR (default: next to this script).
Read-only. Runs nothing it scans except `<tool> --version`.
"""
import fcntl
import hashlib
import json
import os
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlparse

HOME = Path.home()
HERE = Path(__file__).resolve().parent
OUT = HERE
ID_FORMAT = 2  # Bump when the ids compared between scans change.
MAX_BYTES = 50 * 1024 * 1024  # Far above any real config file.
MAX_INT_DIGITS = 4300  # The limit newer versions of Python apply by default.
MAX_LABEL = 500  # Characters kept of a text that is repeated in many rows.
DEFAULT_SKILL_BUDGET = 0.01  # Claude Code's default skillListingBudgetFraction.
CLAUDE = HOME / ".claude"
GROK = HOME / ".grok"

SKILL_HOSTS = [
    ("Claude Code", CLAUDE / "skills", ["claude"]),
    ("Cursor", HOME / ".cursor" / "skills", ["cursor"]),
    ("Cursor (built-in)", HOME / ".cursor" / "skills-cursor", ["cursor"]),
    ("Grok Build CLI", GROK / "skills", ["grok"]),
    ("Grok Build CLI (built-in)", GROK / "bundled" / "skills", ["grok"]),
    ("Gemini CLI", HOME / ".gemini" / "skills", ["gemini"]),
    ("OpenCode", HOME / ".config" / "opencode" / "skills", ["opencode"]),
    ("Shared folder ~/.agents", HOME / ".agents" / "skills", []),
    ("GitHub Copilot", HOME / ".copilot" / "skills", []),
    ("Codex", HOME / ".codex" / "skills", ["codex"]),
    ("Junie", HOME / ".junie" / "skills", []),
]

# Skill folders inside a project. A label ending in " · projects" holds the skills of every project.
PROJECT_SKILL_DIRS = [
    ("Claude Code · projects", ".claude/skills"),
    ("Shared folder .agents · projects", ".agents/skills"),
    ("Cursor · projects", ".cursor/skills"),
    ("Grok Build CLI · projects", ".grok/skills"),
    ("Codex · projects", ".codex/skills"),
    ("Gemini CLI · projects", ".gemini/skills"),
    ("OpenCode · projects", ".opencode/skills"),
    ("GitHub Copilot · projects", ".github/skills"),
    ("Junie · projects", ".junie/skills"),
]

# Agents whose docs say they also load the ones in ~/.claude/agents and a project's .claude/agents
# (December 2026). Their docs say nothing about CLAUDE.md, commands, plugins or MCP servers.
# Cursor CLI only loads the ones of a project.
CLAUDE_AGENTS_READERS = ["Cursor", "Cursor CLI", "Grok Build CLI"]

# What Grok Build's app and Cursor's CLI both read: they share ~/.cursor and a project's .cursor.
CURSOR_SKILLS = ["Cursor · projects", "Shared folder .agents · projects", "Claude Code · projects",
                 "Codex · projects", "Cursor", "Cursor (built-in)", "Shared folder ~/.agents", "Claude Code",
                 "Codex"]

# The skill folders each agent reads, highest priority first, from each agent's docs (December 2026).
# Several read other agents' folders too. "rule" is what happens when two of them hold a skill with the
# same name: "first" uses the first one in this order and ignores the rest, "both" loads every copy,
# "unknown" when the docs do not say. An agent counts only if its "home" folder exists and, when it shares that
# folder with another one, its "tool" is installed.
AGENT_SKILLS = [
    {"agent": "Claude Code", "home": CLAUDE, "rule": "first",
     "reads": ["Claude Code", "Claude Code · projects"]},
    {"agent": "Codex", "home": HOME / ".codex", "rule": "both",
     "reads": ["Shared folder .agents · projects", "Shared folder ~/.agents", "Codex"]},
    {"agent": "Cursor", "home": HOME / ".cursor", "rule": "unknown", "reads": CURSOR_SKILLS},
    # Its docs do not list its folders: they come from the code of version 2026.12.29.
    {"agent": "Cursor CLI", "home": HOME / ".cursor", "tool": "cursor-agent", "rule": "unknown",
     "reads": CURSOR_SKILLS + ["Grok Build CLI · projects", "Grok Build CLI"]},
    # From the guide it installs in ~/.grok/docs, checked with `grok inspect` (version 2.0.31).
    {"agent": "Grok Build CLI", "home": GROK, "tool": "grok", "rule": "first",
     "reads": ["Grok Build CLI · projects", "Shared folder .agents · projects", "Claude Code · projects",
               "Cursor · projects", "Grok Build CLI", "Shared folder ~/.agents", "Claude Code", "Cursor",
               "Grok Build CLI (built-in)"]},
    {"agent": "Gemini CLI", "home": HOME / ".gemini", "rule": "first",
     "reads": ["Shared folder .agents · projects", "Gemini CLI · projects", "Shared folder ~/.agents", "Gemini CLI"]},
    {"agent": "OpenCode", "home": HOME / ".config" / "opencode", "rule": "first",
     "reads": ["OpenCode · projects", "OpenCode", "Shared folder .agents · projects", "Shared folder ~/.agents",
               "Claude Code · projects", "Claude Code"]},
    {"agent": "GitHub Copilot", "home": HOME / ".copilot", "rule": "unknown",
     "reads": ["GitHub Copilot · projects", "Claude Code · projects", "Shared folder .agents · projects",
               "GitHub Copilot", "Claude Code", "Shared folder ~/.agents"]},
    {"agent": "Junie", "home": HOME / ".junie", "rule": "first",
     "reads": ["Junie · projects", "Shared folder .agents · projects", "Junie", "Shared folder ~/.agents"]},
]

# MCP servers of the agents other than Claude Code: global files, then files inside a project.
# From each agent's docs (December 2026). Cursor's docs are now Grok Build's, with the same files.
AGENT_MCP = [
    ("Cursor", [HOME / ".cursor" / "mcp.json"], [".cursor/mcp.json"]),
    ("Gemini CLI", [HOME / ".gemini" / "settings.json"], [".gemini/settings.json"]),
    ("OpenCode", [HOME / ".config" / "opencode" / n for n in ("opencode.json", "opencode.jsonc")],
     ["opencode.json", "opencode.jsonc", ".opencode/opencode.json", ".opencode/opencode.jsonc"]),
]

# Hooks of the agents other than Claude Code: global files, then files inside a project. From each agent's docs
# (December 2026).
AGENT_HOOKS = [
    ("Cursor", [HOME / ".cursor" / "hooks.json"], [".cursor/hooks.json"]),
]
# Folders whose *.json files hold hooks (Grok Build CLI, December 2026).
AGENT_HOOK_DIRS = [
    ("Grok Build CLI", [GROK / "hooks"], [".grok/hooks"]),
]
# Agents whose docs say they also run the hooks in Claude Code's settings, general and per project (December
# 2026). Grok Build has a setting to turn it off, on by default.
CLAUDE_HOOKS_READERS = ["Cursor", "Cursor CLI", "Grok Build CLI"]

# Agent definitions of the agents other than Claude Code: .md files in their own folders, from each agent's
# docs (December 2026). OpenCode also reads subfolders and the "agents" key of its configuration files.
AGENT_AGENTS = [
    ("Cursor", HOME / ".cursor" / "agents", ".cursor/agents"),
    ("Grok Build CLI", GROK / "agents", ".grok/agents"),
    ("Gemini CLI", HOME / ".gemini" / "agents", ".gemini/agents"),
    ("OpenCode", HOME / ".config" / "opencode" / "agents", ".opencode/agents"),
]
# Entries with these names in OpenCode's configuration only adjust the agents it comes with.
OPENCODE_BUILT_IN = {"build", "plan", "general", "explore", "compaction", "title", "summary"}

# Skill folders that Antigravity loads because a skills.json names them: the global one and those of each
# project's .agents folder. These labels are not folders of their own.
DECLARED = "Antigravity CLI (declared)"
DECLARED_PROJECTS = DECLARED + " · projects"
MAX_DECLARED = 1000  # Entries read from one skills.json and the files it inherits.

# Antigravity CLI, which replaced Gemini CLI for personal Google accounts in June 2026 (docs of December 2026).
# It shares ~/.gemini with it and `.agents` with others, so it is only added where it has been run: if not, the
# agents in a project's .agents folder would be listed as its own. The second skill folder is shared with the
# desktop app and comes after the project's.
ANTIGRAVITY_HOME = HOME / ".gemini" / "antigravity-cli"
if os.path.isdir(ANTIGRAVITY_HOME):
    SKILL_HOSTS += [
        ("Antigravity CLI", ANTIGRAVITY_HOME / "skills", ["agy"]),
        ("Antigravity CLI (shared)", HOME / ".gemini" / "config" / "skills", ["agy"]),
        ("Antigravity CLI (built-in)", ANTIGRAVITY_HOME / "builtin" / "skills", ["agy"]),
    ]
    AGENT_SKILLS.append(
        {"agent": "Antigravity CLI", "home": ANTIGRAVITY_HOME, "rule": "first",
         "reads": ["Antigravity CLI", "Gemini CLI", "Shared folder .agents · projects", DECLARED_PROJECTS,
                   "Antigravity CLI (shared)", DECLARED, "Shared folder ~/.agents", "Antigravity CLI (built-in)"]})
    AGENT_MCP.append(
        ("Antigravity CLI", [HOME / ".gemini" / "config" / "mcp_config.json"], [".agents/mcp_config.json"]))
    AGENT_HOOKS.append(("Antigravity CLI", [HOME / ".gemini" / "config" / "hooks.json"], [".agents/hooks.json"]))
    AGENT_AGENTS.append(("Antigravity CLI", HOME / ".gemini" / "config" / "agents", ".agents/agents"))

# Origin for skills that ship with an agent, so they are not shown as the user's own.
BUILT_IN_ORIGIN = {"Cursor (built-in)": "Cursor", "Grok Build CLI (built-in)": "Grok Build CLI",
                   "Antigravity CLI (built-in)": "Antigravity CLI"}

TOOLS = [
    "claude", "gemini", "agy", "opencode", "opencli", "codex", "cursor", "cursor-agent", "grok", "mobiai", "android",
    "gh", "git", "tmux", "brew", "node", "npm", "python3", "go", "cargo",
    "java", "gradle", "adb", "emulator", "xcodebuild", "docker",
]
# An app opened from Finder gets only the system PATH, so usual install folders are searched too.
INSTALL_DIRS = [
    HOME / ".local" / "bin", Path("/opt/homebrew/bin"), Path("/opt/homebrew/sbin"), Path("/usr/local/bin"),
    HOME / ".mobiai" / "bin", HOME / ".opencode" / "bin", HOME / ".cargo" / "bin", HOME / "go" / "bin",
    Path("/usr/local/go/bin"), HOME / ".npm-global" / "bin", HOME / ".volta" / "bin", HOME / ".bun" / "bin",
    HOME / "Library" / "Android" / "sdk" / "platform-tools", HOME / "Library" / "Android" / "sdk" / "emulator",
]
SYSTEM_DIRS = ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
APPS = [
    "Claude.app", "Cursor.app", "Grok Build.app", "OpenCode.app", "Android Studio.app", "Windsurf.app", "Zed.app",
    "Warp.app", "Ghostty.app", "iTerm.app", "Visual Studio Code.app",
    "IntelliJ IDEA.app", "IntelliJ IDEA CE.app", "Xcode.app", "Docker.app",
]
# Folders whose subfolders are projects. Override with AGENT_INVENTORY_PROJECTS (":"-separated).
PROJECT_ROOTS = [Path(x).expanduser() for x in os.environ["AGENT_INVENTORY_PROJECTS"].split(":") if x] \
    if os.environ.get("AGENT_INVENTORY_PROJECTS") else [
        HOME / n for n in ("AndroidStudioProjects", "IdeaProjects", "Projects", "dev", "code", "src")]


def as_dict(value):
    """Config files are not ours: any value in them can have an unexpected type."""
    return value if isinstance(value, dict) else {}


def as_list(value):
    return value if isinstance(value, list) else []


def exists(path):
    try:
        return path.exists()
    except OSError:  # Name too long, no permission...
        return False


def is_dir(path):
    try:
        return path.is_dir()
    except OSError:
        return False


def is_file(path):
    try:
        return path.is_file()
    except OSError:
        return False


def children(path):
    try:
        return sorted(path.iterdir())
    except OSError:
        return []


def read_file(path):
    """Bytes of a regular file of reasonable size: a cloned project can link to /dev/zero."""
    info = Path(path).stat()
    if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_BYTES:
        raise OSError(f"not a readable file: {path}")
    return Path(path).read_bytes()


def parse_int(text):
    """int() takes quadratic time and Python 3.9 sets no limit: one huge number would hang the scan."""
    if len(text) > MAX_INT_DIGITS:
        raise ValueError("integer too long")
    return int(text)


def parse_json(text):
    return json.loads(text, parse_int=parse_int)


def read_json(path, kind=dict):
    """The file's content if it is of the expected type, otherwise an empty one."""
    try:
        value = parse_json(read_file(path).decode("utf-8"))
    except (OSError, ValueError, RecursionError):
        return kind()
    return value if isinstance(value, kind) else kind()


def read_jsonc(path):
    """Like read_json, for files that allow comments and trailing commas."""
    try:
        text = read_file(path).decode("utf-8")
    except (OSError, ValueError):
        return {}
    # Strings are matched first so that a URL inside one is not taken for a comment.
    # The closing quote is optional: requiring it makes every quote of an unclosed string read to the end again.
    string = r'"(?:\\.|[^"\\])*"?'
    clean = re.sub(string + r"|//[^\n]*|/\*[\s\S]*?(?:\*/|\Z)",
                   lambda m: m.group(0) if m.group(0)[0] == '"' else " ", text)
    clean = re.sub(string + r"|,(?=\s*[}\]])", lambda m: "" if m.group(0) == "," else m.group(0), clean)
    for candidate in (text, clean):
        try:
            return as_dict(parse_json(candidate))
        except (ValueError, RecursionError):
            continue
    return {}


def frontmatter(path):
    try:
        text = read_file(path).decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "\n")
    except OSError:
        return {}
    if not text.startswith("---"):
        return {}
    end = text.find("\n---", 3)
    if end == -1:
        return {}
    out, key, buf = {}, None, []

    def flush():
        if key is not None:
            out[key] = " ".join(s.strip() for s in buf if s.strip()).strip().strip("\"'")

    for line in text[3:end].strip("\n").split("\n"):
        m = re.match(r"^([A-Za-z0-9_-]+):\s*(.*)$", line)
        if m and not line.startswith((" ", "\t")):
            flush()
            key, val = m.group(1), m.group(2).strip()
            buf = [] if val in (">", "|", ">-", "|-") else [val]
        elif key is not None:
            buf.append(line)
    flush()
    return out


def file_hash(path):
    try:
        return hashlib.sha1(read_file(path)).hexdigest()[:8]
    except OSError:
        return ""


def real_path(path):
    """Where a path really points. A folder linked to another (.claude/skills -> .agents/skills, a common
    way to share skills between agents) holds the same files, which are one skill, not two copies."""
    try:
        return os.path.realpath(path)
    except (OSError, ValueError):
        return path


def unique_files(pairs, path_of):
    seen, out = set(), []
    for item in pairs:
        key = real_path(path_of(item))
        if key not in seen:
            seen.add(key)
            out.append(item)
    return out


def folder_of(host):
    """The folder a skills label stands for, as the user would write it."""
    for label, folder in PROJECT_SKILL_DIRS:
        if label == host:
            return folder
    for label, root, _ in SKILL_HOSTS:
        if label == host:
            return str(root).replace(str(HOME), "~", 1)
    return host


def declared_folder(skill):
    """The folder holding a skill named by a skills.json: relative inside its project, otherwise from ~."""
    folder = os.path.dirname(os.path.dirname(skill["path"]))
    project = skill.get("project")
    if project and folder.startswith(project + os.sep):
        return folder[len(project) + 1:]
    home = str(HOME)
    return "~" + folder[len(home):] if folder == home or folder.startswith(home + os.sep) else folder


def strings(value):
    return [x for x in as_list(value) if isinstance(x, str) and x]


def matches(folder, pattern):
    """A name matches the folder's own; with a "/", the end of its path. No wildcards."""
    return str(folder).endswith(pattern) if "/" in pattern else folder.name == pattern


def declared_skills(manifest):
    """The skill folders a skills.json names, and the folders it looks in.

    "entries" are folders scanned one level deep, "inherits" other files of the same kind. Each can narrow
    what it brings with "include_only" and "exclude", and a top-level "exclude" hides from all of them.
    """
    found, roots, hidden, seen = [], [], [], set()
    budget = [MAX_DECLARED]

    def items(data, key, base):
        for item in as_list(data.get(key)):
            item = as_dict(item)
            text = item.get("path")
            if not isinstance(text, str) or not text or "\0" in text or budget[0] <= 0:
                continue
            budget[0] -= 1
            if text == "~" or text.startswith("~/"):
                text = str(HOME) + text[1:]
            yield Path(os.path.normpath(os.path.join(str(base), text))), item

    def read(file, filters):
        key = real_path(file)
        if key in seen:
            return
        seen.add(key)
        data = read_jsonc(file)
        # Relative paths start where the .agents folder is, or next to the global file.
        base = file.parent.parent if file.parent.name.startswith(".") else file.parent
        hidden.extend(strings(data.get("exclude")))
        for root, item in items(data, "entries", base):
            roots.append(root)
            only = strings(item.get("include_only"))
            if only:
                picked = [root / n for n in only
                          if "\0" not in n and not n.startswith("/") and ".." not in Path(n).parts]
            else:
                picked = children(root)
            skip = strings(item.get("exclude"))
            found.extend(d for d in picked
                         if not any(matches(d, x) for x in skip) and all(f(d) for f in filters))
        for other, item in items(data, "inherits", base):
            only, skip = strings(item.get("include_only")), strings(item.get("exclude"))
            read(other, filters + [lambda d, only=only, skip=skip:
                                   (not only or any(matches(d, x) for x in only))
                                   and not any(matches(d, x) for x in skip)])

    read(manifest, [])
    found = [d for d in found if not any(matches(d, x) for x in hidden)]
    # An "include_only" subpath puts skills below the entry's folder: that one counts as read too.
    return found, roots + [d.parent for d in found]


def installed_agents():
    """Agents whose folder exists. Checked before running any `--version`: some tools create their folder
    on first run, which would make an agent look installed because of the scan itself."""
    dirs = search_path()
    return {a["agent"] for a in AGENT_SKILLS
            if is_dir(a["home"]) and ("tool" not in a or tool_path(a["tool"], dirs))}


def project_names(paths):
    """Path -> folder name, with the parent folder in front when two projects share the name."""
    names = [Path(p).name for p in paths]
    return {p: name if names.count(name) == 1 else f"{Path(p).parent.name}/{name}"
            for p, name in zip(paths, names)}


def find_clashes(skills, installed):
    """Skills an agent finds twice by name in the same session: everywhere, or while in one project.

    Plugin skills are left out: Claude Code namespaces them, so they never share a name with others.
    """
    projects = sorted({s["project"] for host, items in skills.items() if host.endswith(" · projects") for s in items})
    names = project_names(projects)
    out = []
    for agent in AGENT_SKILLS:
        if agent["agent"] not in installed:
            continue
        for project in [None] + projects:
            found = {}
            for host in agent["reads"]:
                in_project = host.endswith(" · projects")
                for s in skills.get(host, []):
                    if s["origin"].startswith("plugin: "):
                        continue
                    if in_project and s["project"] != project:
                        continue
                    found.setdefault(s["name"].lower(), []).append((host, s))
            for name, copies in sorted(found.items()):
                copies = unique_files(copies, lambda c: c[1]["path"])
                # Clashes between global folders are listed once, for every session, not again per project.
                if len(copies) < 2 or (project and not any(h.endswith(" · projects") for h, _ in copies)):
                    continue
                rule = agent["rule"]
                outcome = {"first": "ignored", "both": "loaded_twice"}.get(rule, "unclear")
                out.append({
                    "agent": agent["agent"], "project": names.get(project, ""), "name": name, "outcome": outcome,
                    "identical": len({s["hash"] for _, s in copies}) == 1,
                    "extra_tokens": sum(s["tokens"] for _, s in copies[1:]) if rule == "both" else 0,
                    "copies": [{"folder": declared_folder(s) if h.startswith(DECLARED) else folder_of(h),
                                "origin": s["origin"], "tokens": s["tokens"],
                                "modified": s["modified"], "path": s["path"],
                                "used": (i == 0) if rule == "first" else None}
                               for i, (h, s) in enumerate(copies)],
                })
    return out


def find_duplicates(skills):
    groups = {}
    for host, items in skills.items():
        for s in items:
            folder = declared_folder(s) if host == DECLARED_PROJECTS else folder_of(host)
            groups.setdefault(s["name"].lower(), []).append({
                "where": host if not s["origin"].startswith("project") else f"{s['origin']} · {folder}",
                "origin": s["origin"], "hash": s["hash"], "modified": s["modified"], "path": s["path"],
                "tokens": s["tokens"],
            })
    out = []
    for name, places in sorted(groups.items()):
        places = unique_files(places, lambda p: p["path"])
        # Two programs that ship the same skill are not copies to clean up.
        if len(places) > 1 and any(p["where"] not in BUILT_IN_ORIGIN for p in places):
            out.append({"name": name, "count": len(places),
                        "identical": len({p["hash"] for p in places}) == 1, "places": places})
    return out


def day(path):
    try:
        return time.strftime("%Y-%m-%d", time.localtime(Path(path).stat().st_mtime))
    except OSError:
        return ""


def catalog_origins():
    root = HOME / ".mobiai" / "cache" / "catalog"
    origins = {}
    if is_dir(root):
        for sk in root.rglob("SKILL.md"):
            origins[sk.parent.name] = "Google (via MobiAI)" if "/google/" in str(sk) else "MobiAI"
    return origins


def scan_skills(root, origins, source=None, folders=None):
    """The skills right inside `root`, or the ones in `folders`."""
    items = []
    for d in children(root) if folders is None else folders:
        sk = d / "SKILL.md"
        if d.name.startswith(".") or not exists(sk):
            continue
        fm = frontmatter(sk)
        name = fm.get("name") or d.name
        # Antigravity ships three variants of one skill under the same name.
        if source and any(s["name"] == name for s in items):
            continue
        desc = fm.get("description", "")
        origin = source or ("Symlink" if d.is_symlink() else origins.get(d.name, "Own or other"))
        items.append({
            "name": name, "origin": origin, "desc": desc,
            "tokens": (len(name) + len(desc)) // 4, "modified": day(sk),
            "path": str(sk), "hash": file_hash(sk),
        })
    return items


def scan_md_dir(root, source):
    items = []
    for f in children(root):
        if not f.name.endswith(".md"):
            continue
        fm = frontmatter(f)
        tools = fm.get("tools", "")
        items.append({
            "name": fm.get("name") or f.stem, "source": source,
            "model": fm.get("model", "inherit"), "tools": tools,
            "desc": fm.get("description", ""), "modified": day(f),
        })
    return items


def agent_agents(project=None):
    """Agents defined for the agents in AGENT_AGENTS: the global ones, or those of one project."""
    rows = []
    for agent, global_dir, project_dir in AGENT_AGENTS:
        root = project / project_dir if project else global_dir
        prefix = f"project: {project.name} · " if project else "~/"
        base = project or HOME
        found = scan_md_dir(root, f"{prefix}{root.relative_to(base)}")
        if agent == "OpenCode":
            for folder in sorted(nested_dirs(root)):
                for row in scan_md_dir(folder, f"{prefix}{root.relative_to(base)}"):
                    row["name"] = f"{folder.relative_to(root)}/{row['name']}"
                    found.append(row)
            global_files, project_files = next((g, p) for a, g, p in AGENT_MCP if a == agent)
            for file in ([project / f for f in project_files] if project else global_files):
                for name, cfg in as_dict(read_jsonc(file).get("agents")).items():
                    if name not in OPENCODE_BUILT_IN:
                        cfg = as_dict(cfg)
                        found.append({"name": name, "source": f"{prefix}{file.relative_to(base)}",
                                      "model": str(cfg.get("model") or "inherit"), "tools": "",
                                      "desc": str(cfg.get("description") or ""), "modified": day(file)})
        if agent == "Antigravity CLI":  # Also <name>/agent.md, one level deep.
            for folder in children(root):
                if is_file(folder / "agent.md"):
                    for row in scan_md_dir(folder, f"{prefix}{root.relative_to(base)}"):
                        if row["name"] == "agent":
                            row["name"] = folder.name
                        found.append(row)
        for row in found:
            row["agent"] = agent
        rows += found
    return rows


def nested_dirs(root, depth=4):
    """Folders inside another, without following links, so a loop cannot trap the scan."""
    out = []
    for d in children(root):
        if is_dir(d) and not d.is_symlink():
            out.append(d)
            if depth > 1:
                out += nested_dirs(d, depth - 1)
    return out


def text_hash(text):
    return hashlib.sha1(str(text).encode("utf-8", "replace")).hexdigest()[:8]


def shorten(text):
    """A text cut to MAX_LABEL. The hash keeps two long ones apart and notices a change in what was cut."""
    text = str(text)
    return text if len(text) <= MAX_LABEL else f"{text[:MAX_LABEL]}… {text_hash(text)}"


def flatten_hooks(data, source, file, project="", direct=False):
    """`direct` also takes the hooks listed right under the event, without a group: Claude Code ignores them."""
    # Each hook repeats its event and matcher: uncut, a small file with long ones would fill the memory.
    rows = []
    for event, groups in as_dict(data.get("hooks")).items():
        event = shorten(event)
        for g in map(as_dict, as_list(groups)):
            matcher = shorten(g.get("matcher", ""))
            alone = direct and "hooks" not in g and any(k in g for k in ("command", "prompt", "url"))
            for h in [g] if alone else map(as_dict, as_list(g.get("hooks"))):
                rows.append({
                    "event": event, "matcher": matcher,
                    "type": str(h.get("type", "")),
                    # Never the text: it can carry tokens. The hash is enough to notice changes.
                    "hash": text_hash(h.get("command") or h.get("prompt") or h.get("url") or ""),
                    "source": source, "file": str(file), "project": project,
                })
    return rows


def agent_hooks(project=None):
    """Hooks of the agents in AGENT_HOOKS and AGENT_HOOK_DIRS: the global ones, or those of one project."""
    rows = []
    sources = [(agent, [project / f for f in p_files] if project else g_files)
               for agent, g_files, p_files in AGENT_HOOKS]
    sources += [(agent, [f for d in ([project / f for f in p_dirs] if project else g_dirs)
                         for f in children(d) if f.suffix == ".json" and is_file(f)])
                for agent, g_dirs, p_dirs in AGENT_HOOK_DIRS]
    for agent, files in sources:
        for file in files:
            if project:
                source = f"project: {project.name} · {file.relative_to(project)}"
            else:
                source = f"~/{file.relative_to(HOME)}"
            data = read_json(file)
            # Antigravity has named groups, each with its events and an optional "enabled".
            groups = map(as_dict, data.values()) if agent == "Antigravity CLI" else [as_dict(data.get("hooks"))]
            for events in groups:
                for row in flatten_hooks({"hooks": events}, source, file, project.name if project else "", True):
                    row.update(agent=agent, type=row["type"] or "command", enabled=events.get("enabled") is not False)
                    rows.append(row)
    return rows


def safe_url(url):
    """URL without user, password, query or fragment, any of which can hold a token."""
    try:
        u = urlparse(str(url))
    except ValueError:
        return ""
    if not u.netloc:
        return str(url).split("?")[0].split("#")[0].rsplit("@", 1)[-1]
    return f"{u.scheme}://{u.netloc.rsplit('@', 1)[-1]}{u.path}"


def url_host(url):
    try:
        return urlparse(safe_url(url)).netloc
    except ValueError:  # What is left after removing the user can be an invalid URL.
        return ""


def program_name(command):
    """Program only: some configs put the arguments, secrets included, in the same string."""
    command = str(command)
    if not os.path.exists(command):
        command = (command.split() or [""])[0]
        if "=" in command:  # A variable set in front of the program, such as API_KEY=... server
            return ""
    return Path(command).name


def mcp_rows(servers, source, agent="Claude Code", file="", project=""):
    rows = []
    for name, cfg in as_dict(servers).items():
        cfg = as_dict(cfg)
        # httpUrl: Gemini CLI. serverUrl: Antigravity CLI.
        url = cfg.get("httpUrl") or cfg.get("serverUrl") or cfg.get("url")
        kind = cfg.get("type") or ("stdio" if "command" in cfg else "http" if url else "?")
        kind = {"local": "stdio", "remote": "http"}.get(str(kind), kind)  # OpenCode's names.
        if "command" in cfg:
            command = cfg["command"]
            if isinstance(command, list):  # OpenCode: the program and its arguments. Only the program is kept.
                command = command[0] if command else ""
            target = program_name(command)
        elif url:
            target = url_host(url)
        else:
            target = ""
        rows.append({"name": name, "type": str(kind), "target": target,
                     "env_vars": len(as_dict(cfg.get("env"))) + len(as_dict(cfg.get("environment"))),
                     "source": source, "agent": agent, "file": str(file), "project": project,
                     "enabled": cfg.get("disabled") is not True and cfg.get("enabled") is not False})
    return rows


def agent_mcp(project=None):
    """MCP servers of the agents in AGENT_MCP: the global ones, or those of one project."""
    rows = []
    for agent, global_files, project_files in AGENT_MCP:
        for file in ([project / f for f in project_files] if project else global_files):
            data = read_jsonc(file)
            if agent == "OpenCode":
                servers = as_dict(data.get("mcp"))
                # Version 2 puts the servers under "servers" and still loads the ones right under "mcp".
                if isinstance(servers.get("servers"), dict) and "command" not in servers["servers"]:
                    servers = {**servers, **servers["servers"]}
                servers = {k: v for k, v in servers.items() if isinstance(v, dict) and ("command" in v or "url" in v)}
            else:
                servers = data.get("mcpServers")
            if project:
                source = f"project: {project.name} · {file.relative_to(project)}"
            else:
                source = f"~/{file.relative_to(HOME)}"
            rows += mcp_rows(servers, source, agent, file, project.name if project else "")
    return rows


def scan_plugins(settings_enabled):
    data = as_dict(read_json(CLAUDE / "plugins" / "installed_plugins.json").get("plugins"))
    plugins, skills, agents, commands, hooks, mcps = [], [], [], [], [], []
    for key, entries in data.items():
        for i, e in enumerate(map(as_dict, as_list(entries))):
            path = Path(str(e.get("installPath", "")))
            enabled = settings_enabled.get(key)
            label = f"plugin: {key.split('@')[0]}"
            manifest = read_json(path / ".claude-plugin" / "plugin.json")
            parts = [k for k in ("lspServers", "mcpServers", "hooks") if k in manifest]
            if exists(path / ".lsp.json"):
                parts.append("lspServers")
            p_skills = scan_skills(path / "skills", {}, label)
            p_agents = scan_md_dir(path / "agents", label)
            p_cmds = scan_md_dir(path / "commands", label)
            p_hooks = flatten_hooks(read_json(path / "hooks" / "hooks.json"), label, path / "hooks" / "hooks.json")
            p_mcp = mcp_rows(read_json(path / ".mcp.json").get("mcpServers"), label)
            for lst, extra in ((p_skills, skills), (p_agents, agents), (p_cmds, commands),
                               (p_hooks, hooks), (p_mcp, mcps)):
                if i == 0:  # Installed in two scopes it is still one plugin for the agents that borrow it.
                    for row in lst:
                        row["plugin"] = key
                extra.extend(lst)
            plugins.append({
                "name": key, "version": str(e.get("version", "")), "scope": str(e.get("scope", "")),
                "enabled": "yes" if enabled else ("no" if enabled is False else "not set"),
                "installed": str(e.get("installedAt") or "")[:10],
                "skills": len(p_skills), "agents": len(p_agents), "commands": len(p_cmds),
                "hooks": len(p_hooks), "mcp": len(p_mcp),
                "other": ", ".join(parts),
            })
    return plugins, skills, agents, commands, hooks, mcps


def scan_marketplaces(settings):
    rows = []
    for name, m in read_json(CLAUDE / "plugins" / "known_marketplaces.json").items():
        m = as_dict(m)
        src = as_dict(m.get("source"))
        rows.append({"name": name, "repo": src.get("repo") or safe_url(src.get("url", "")),
                     "updated": str(m.get("lastUpdated") or "")[:10]})
    known = {r["name"] for r in rows}
    for name, m in as_dict(settings.get("extraKnownMarketplaces")).items():
        if name not in known:
            src = as_dict(as_dict(m).get("source"))
            rows.append({"name": name, "repo": src.get("repo", ""), "updated": "settings only"})
    return rows


def search_path():
    """PATH plus INSTALL_DIRS, with system folders last so user installs win over the macOS ones."""
    current = [d for d in os.environ.get("PATH", "").split(os.pathsep) if d]
    # Relative entries are dropped so nothing is run from whatever folder the scan starts in.
    dirs = [d for d in current if os.path.isabs(d) and d not in SYSTEM_DIRS] + [str(d) for d in INSTALL_DIRS] + SYSTEM_DIRS
    return os.pathsep.join(dict.fromkeys(dirs))


def in_grok_home(path):
    return real_path(path).startswith(real_path(GROK) + os.sep)


def tool_path(name, dirs):
    """Where a tool is, or None. Cursor's CLI can switch itself to Grok Build's, and Grok's installer also creates
    `agent` and `cursor-agent`: what counts is the program behind each name."""
    path = shutil.which(name, path=dirs)
    agent = shutil.which("agent", path=dirs) if name in ("cursor-agent", "grok") else None
    if name == "grok":
        # Another program can have the name, and then the switch leaves it alone and only takes `agent`.
        found = [path, agent, shutil.which(str(GROK / "bin" / "grok"))]
        return next((p for p in found if p and in_grok_home(p)), None)
    if name == "cursor-agent" and path:
        # After the switch, an old copy hands over to Grok while this record is there.
        record = read_json(HOME / ".cursor" / "grok-switch.json")
        switched = record.get("state") == "active" and agent and in_grok_home(agent)
        return None if switched or in_grok_home(path) else path
    if name == "cursor" and path and CURSOR_SHIM in read_start(path):
        # That script runs the next `cursor` in the PATH, if there is one: the editor's.
        found = [shutil.which(name, path=d) for d in dirs.split(os.pathsep)]
        return next((p for p in found if p and CURSOR_SHIM not in read_start(p)), None)
    return path


# In the `cursor` script that Cursor's CLI installs, which only looks for the editor's.
CURSOR_SHIM = b"excluding the current shim"


def read_start(path):
    try:
        with open(path, "rb") as file:
            return file.read(65536)
    except OSError:
        return b""


# xcodebuild rejects the usual --version and prints its error-bundle message instead.
TOOL_VERSION_FLAG = {"xcodebuild": "-version"}


def tool_version(binary, path, name):
    try:
        # Scripts such as npm need the same PATH to find their interpreter.
        out = subprocess.run([binary, TOOL_VERSION_FLAG.get(name, "--version")], capture_output=True, text=True,
                             timeout=4, stdin=subprocess.DEVNULL, env={**os.environ, "PATH": path})
        line = (out.stdout or out.stderr).strip().splitlines()
        return line[0][:80] if line else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def app_version(app):
    """Version of an app bundle: some agents are installed only as an app, with no CLI in PATH."""
    try:
        info = plistlib.loads(read_file(app / "Contents" / "Info.plist"))
    except Exception:  # plistlib lets through whatever its parsers raise on a broken file.
        return ""
    return str(as_dict(info).get("CFBundleShortVersionString") or "")[:80]


def scan_tools():
    rows = []
    dirs = search_path()
    for t in TOOLS:
        path = tool_path(t, dirs)
        rows.append({"name": t, "installed": bool(path), "path": path or "",
                     "version": tool_version(path, dirs, t) if path else ""})
    apps = []
    for a in APPS:
        for base in (Path("/Applications"), HOME / "Applications"):
            if exists(base / a):
                apps.append({"name": a[:-4], "path": str(base / a), "version": app_version(base / a)})
                break
    return rows, apps


def skill_budget(settings):
    """Tokens Claude Code sets aside for its skill list: a fraction of the model's context window.

    An estimate: the window is 1M for a model named with [1m] and 200k otherwise.
    """
    fraction = settings.get("skillListingBudgetFraction")
    if isinstance(fraction, bool) or not isinstance(fraction, (int, float)) or not 0 < fraction <= 1:
        fraction = DEFAULT_SKILL_BUDGET
    window = 1000000 if "[1m]" in str(settings.get("model", "")) else 200000
    return {"context_window": window, "skill_budget_tokens": int(window * fraction)}


def project_dirs(claude_json):
    """Folders inside PROJECT_ROOTS, plus every folder Claude Code was opened in, wherever it is.

    ~/.claude.json lists the latter under "projects". Worktrees and the home folder are left out:
    they would count the same skills twice.
    """
    found = [p for root in PROJECT_ROOTS for p in children(root) if not p.name.startswith(".") and is_dir(p)]
    for key in as_dict(claude_json.get("projects")):
        try:
            p = Path(str(key))
            if p.is_absolute() and p != HOME and "/.claude/worktrees/" not in str(p) and p.is_dir():
                found.append(p)
        except (OSError, ValueError):  # ValueError: a path with a NUL character.
            continue
    out, seen = [], set()
    for p in found:
        try:
            real = p.resolve()
        except (OSError, RuntimeError):
            continue
        if real not in seen:
            seen.add(real)
            out.append(p)
    return out


def scan_projects(origins, claude_json, declared_roots):
    rows, skills, agents, hooks, mcps = [], {}, [], [], []
    for p in project_dirs(claude_json):
        c = p / ".claude"
        label = p.name
        p_sk = []
        for host, folder in PROJECT_SKILL_DIRS:
            found = scan_skills(p / folder, origins, f"project: {label}")
            for s in found:
                s["project"] = str(p)  # Two projects can share the name in "origin".
            if found:
                skills.setdefault(host, []).extend(found)
                p_sk += found
        if os.path.isdir(ANTIGRAVITY_HOME):
            folders, roots = declared_skills(p / ".agents" / "skills.json")
            declared_roots += roots
            found = scan_skills(None, origins, f"project: {label}", folders)
            for s in found:
                s["project"] = str(p)
            if found:
                skills.setdefault(DECLARED_PROJECTS, []).extend(found)
                counted = {real_path(s["path"]) for s in p_sk}
                p_sk += [s for s in found if real_path(s["path"]) not in counted]
        p_ag = scan_md_dir(c / "agents", f"project: {label}") + agent_agents(p)
        p_cmd = scan_md_dir(c / "commands", f"project: {label}")
        p_hk = []
        for f in ("settings.json", "settings.local.json"):
            p_hk += flatten_hooks(read_json(c / f), f"project: {label}", c / f, label)
        p_hk += agent_hooks(p)
        p_mcp = mcp_rows(read_json(p / ".mcp.json").get("mcpServers"), f"project: {label}",
                         file=p / ".mcp.json", project=label) + agent_mcp(p)
        wt = c / "worktrees"
        n_wt = len([x for x in children(wt) if is_dir(x)])
        doc = [n for n in ("CLAUDE.md", "AGENTS.md") if exists(p / n)]
        agents += p_ag
        hooks += p_hk
        mcps += p_mcp
        rows.append({
            "name": label, "skills": len(p_sk), "agents": len(p_ag), "commands": len(p_cmd),
            "hooks": len(p_hk), "mcp": len(p_mcp), "worktrees": n_wt,
            "docs": ", ".join(doc), "path": str(p),
        })
    return rows, skills, agents, hooks, mcps


def collect():
    agents_found = installed_agents()
    origins = catalog_origins()
    settings = read_json(CLAUDE / "settings.json")
    local = read_json(CLAUDE / "settings.local.json")
    enabled = dict(as_dict(settings.get("enabledPlugins")))
    enabled.update(as_dict(local.get("enabledPlugins")))

    plugins, p_skills, p_agents, p_cmds, p_hooks, p_mcp = scan_plugins(enabled)
    claude_json = read_json(HOME / ".claude.json")
    declared_roots = []
    proj_rows, pr_skills, pr_agents, pr_hooks, pr_mcp = scan_projects(origins, claude_json, declared_roots)

    skills = {}
    for label, root, _ in SKILL_HOSTS:
        skills[label] = scan_skills(root, origins, BUILT_IN_ORIGIN.get(label))
    skills["Claude Code"] += p_skills
    if os.path.isdir(ANTIGRAVITY_HOME):
        folders, roots = declared_skills(HOME / ".gemini" / "config" / "skills.json")
        declared_roots += roots
        skills[DECLARED] = scan_skills(None, origins, folders=folders)
    for host, items in pr_skills.items():
        skills.setdefault(host, []).extend(items)

    user_agents = scan_md_dir(CLAUDE / "agents", "user")
    agents = user_agents + agent_agents() + p_agents + pr_agents

    hooks = (flatten_hooks(settings, "settings.json", CLAUDE / "settings.json")
             + flatten_hooks(local, "settings.local.json", CLAUDE / "settings.local.json")
             + agent_hooks() + p_hooks + pr_hooks)

    desktop = HOME / "Library/Application Support/Claude/claude_desktop_config.json"
    mcps = (mcp_rows(claude_json.get("mcpServers"), "~/.claude.json", file=HOME / ".claude.json")
            + mcp_rows(read_json(CLAUDE / "mcp.json").get("mcpServers"), "~/.claude/mcp.json",
                       file=CLAUDE / "mcp.json")
            + mcp_rows(read_json(CLAUDE / "claude_desktop_config.json").get("mcpServers"),
                       "~/.claude/claude_desktop_config.json", file=CLAUDE / "claude_desktop_config.json")
            + mcp_rows(read_json(desktop).get("mcpServers"), "desktop app", "Claude app", desktop)
            + agent_mcp() + p_mcp + pr_mcp)
    for path, proj in as_dict(claude_json.get("projects")).items():
        mcps += mcp_rows(as_dict(proj).get("mcpServers"), f"~/.claude.json · {Path(path).name}",
                         file=HOME / ".claude.json", project=Path(path).name)

    tools, apps = scan_tools()
    perms = as_dict(settings.get("permissions"))
    local_perms = as_dict(local.get("permissions"))
    config = {
        "model": settings.get("model", "(default)"),
        "skillListingBudgetFraction": settings.get("skillListingBudgetFraction", "(default 0.01)"),
        "permissions_allow": len(as_list(perms.get("allow"))) + len(as_list(local_perms.get("allow"))),
        "permissions_deny": len(as_list(perms.get("deny"))),
        "settings_keys": sorted(settings.keys()),
        "env": sorted(as_dict(settings.get("env")).keys()),
    }
    config.update(skill_budget(settings))
    return {
        "generated": time.strftime("%Y-%m-%d %H:%M"),
        "config": config, "skills": skills, "agents": agents, "commands":
        scan_md_dir(CLAUDE / "commands", "user") + p_cmds, "plugins": plugins,
        "marketplaces": scan_marketplaces(settings), "hooks": hooks, "mcp": mcps,
        "tools": tools, "apps": apps, "projects": proj_rows,
        "duplicates": find_duplicates(skills), "clashes": find_clashes(skills, agents_found),
        "declared_folders": sorted({str(root) for root in declared_roots}),
        "reads": {a["agent"]: a["reads"] for a in AGENT_SKILLS}, "claude_agents_readers": CLAUDE_AGENTS_READERS,
        "claude_hooks_readers": CLAUDE_HOOKS_READERS,
        # Whose files of each kind are read, so that the app tells "none" from "not read".
        "covers": {kind: ["Claude Code"] + [agent for agent, _, _ in table] for kind, table in
                   (("agents", AGENT_AGENTS), ("mcp", AGENT_MCP), ("hooks", AGENT_HOOKS + AGENT_HOOK_DIRS))},
    }


def hook_id(h):
    return f"Hook · {h['source']} · {h['event']} · {h['matcher']} · {h['hash']}"


def ids(data):
    out = set()
    # A declared skill that also sits in a folder of its own is already counted there.
    listed = {real_path(s["path"]) for host, items in data["skills"].items()
              if not host.startswith(DECLARED) for s in items}
    for host, items in data["skills"].items():
        out |= {f"Skill · {host} · {s['name']}" for s in items
                if not (host.startswith(DECLARED) and real_path(s["path"]) in listed)}
    out |= {f"Agent · {a['source']} · {a['name']}" for a in data["agents"]}
    out |= {f"Command · {c['source']} · {c['name']}" for c in data["commands"]}
    out |= {f"Plugin · {p['name']}" for p in data["plugins"]}
    out |= {hook_id(h) for h in data["hooks"]}
    out |= {f"MCP · {m['source']} · {m['name']}" for m in data["mcp"]}
    out |= {f"Tool · {t['name']}" for t in data["tools"] if t["installed"]}
    out |= {f"App · {a['name']}" for a in data["apps"]}
    return out


def read_places(projects, declared):
    """Everywhere the scanner looks: global skill folders, projects, their skill folders, the files of
    AGENT_MCP and AGENT_HOOKS, the folders of AGENT_AGENTS and those a skills.json names, even empty or missing ones.
    Also the names in TOOLS, so that one only a newer scanner looks for does not seem just installed."""
    return ({str(root) for _, root, _ in SKILL_HOSTS} | set(projects)
            | {str(Path(p) / folder) for p in projects for _, folder in PROJECT_SKILL_DIRS}
            | {str(f) for _, files, _ in AGENT_MCP + AGENT_HOOKS + AGENT_HOOK_DIRS for f in files}
            | {str(Path(p) / f) for p in projects for _, _, files in AGENT_MCP + AGENT_HOOKS + AGENT_HOOK_DIRS for f in files}
            | {str(folder) for _, folder, _ in AGENT_AGENTS}
            | {str(Path(p) / folder) for p in projects for _, _, folder in AGENT_AGENTS}
            | {f"tool: {t}" for t in TOOLS} | set(declared))


# Tools added in the version that began saving their names in "sources": the rest were already looked for.
FIRST_SAVED_TOOLS = {"cursor-agent", "grok"}


def places_before(last, projects):
    """What the previous scan read. A last.json from before this was saved comes from a scanner that read
    the global folders and, inside PROJECT_ROOTS only, each project and its .claude/skills."""
    tools = {f"tool: {t}" for t in TOOLS if t not in FIRST_SAVED_TOOLS}
    if "sources" in last:
        saved = {str(f) for f in as_list(last.get("sources"))}
        return saved if any(f.startswith("tool: ") for f in saved) else saved | tools
    old = {p for p in projects if Path(p).parent in PROJECT_ROOTS}
    return {str(root) for _, root, _ in SKILL_HOSTS} | old | {str(Path(p) / ".claude/skills") for p in old} | tools


def already_there(data, added, before):
    """The added ids that only come from a place read for the first time: they are not new installs.

    Plugin skills never count: their folder is not one of read_places(), and a new plugin is an install.
    """
    projects = {}
    for p in data["projects"]:
        projects.setdefault(p["name"], set()).add(p["path"])
    new = read_places({p["path"] for p in data["projects"]}, data["declared_folders"]) - before
    folders = {f"Tool · {t}": {f"tool: {t}"} for t in TOOLS}
    for host, items in data["skills"].items():
        for s in items:
            folders.setdefault(f"Skill · {host} · {s['name']}", set()).add(str(Path(s["path"]).parent.parent))
    for m in data["mcp"]:
        if m["agent"] in {agent for agent, _, _ in AGENT_MCP}:
            folders.setdefault(f"MCP · {m['source']} · {m['name']}", set()).add(m["file"])
    hook_dirs = ({str(d) for _, dirs, _ in AGENT_HOOK_DIRS for d in dirs}
                 | {str(Path(p["path"]) / d) for p in data["projects"] for _, _, dirs in AGENT_HOOK_DIRS for d in dirs})
    for h in data["hooks"]:
        if h.get("agent"):
            parent = str(Path(h["file"]).parent)
            folders.setdefault(hook_id(h), set()).add(parent if parent in hook_dirs else h["file"])
    # Agents carry no path: their source is the folder, from the home or from a project with that name.
    for a in data["agents"]:
        if a.get("agent"):
            place = a["source"].split(" · ")[-1]
            roots = (projects.get(a["source"][len("project: "):].rsplit(" · ", 1)[0], set())
                     if a["source"].startswith("project: ") else {str(HOME)})
            folders.setdefault(f"Agent · {a['source']} · {a['name']}", set()).update(
                str(Path(root) / place.replace("~/", "")) for root in roots)
    # The rest of a project (agents, hooks, MCP servers) goes with the project itself.
    prefixes = tuple(f"{kind} · project: {name} · " for name, paths in projects.items() if paths <= new
                     for kind in ("Agent", "Hook", "MCP"))
    return [i for i in added if (folders[i] <= new if i in folders else i.startswith(prefixes))]


def encodable(value):
    """JSON allows lone surrogates, which cannot be written as UTF-8: they become "?"."""
    return json.loads(json.dumps(value, ensure_ascii=False).encode("utf-8", "replace"))


def write_private(path, text):
    """Replaces the file in one step, so a failure never leaves it empty or half written."""
    tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
    try:
        tmp.write_text(text, encoding="utf-8")
        tmp.chmod(0o600)
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            tmp.unlink()


def history_entry(entry):
    """The app needs these three fields with these types in every entry."""
    out = {"when": str(entry.get("when", "")),
           "added": [english_id(str(i)) for i in as_list(entry.get("added"))],
           "removed": [english_id(str(i)) for i in as_list(entry.get("removed"))]}
    found = [english_id(str(i)) for i in as_list(entry.get("found"))]
    if found:
        out["found"] = found
    if entry.get("note"):
        out["note"] = str(entry["note"])
    return out


def without_hooks(items):
    return [i for i in items if not str(i).startswith("Hook · ")]


def english_id(item):
    """The first versions wrote some words of the ids in Spanish. Without this, the scan after updating would
    report those agents and commands as removed and added."""
    parts = item.split(" · ")
    parts[0] = {"Agente": "Agent", "Herramienta": "Tool"}.get(parts[0], parts[0])
    if len(parts) > 2:
        if parts[0] in ("Agent", "Command") and parts[1] == "usuario":
            parts[1] = "user"
        if parts[0] == "Skill" and parts[-2] == "proyectos":
            parts[-2] = "projects"
        if parts[1].startswith("proyecto: "):
            parts[1] = "project: " + parts[1][len("proyecto: "):]
    return " · ".join(parts)


def track_changes(data):
    last_file, log_file = OUT / "last.json", OUT / "changes.json"
    current = sorted(ids(data))
    projects = {p["path"] for p in data["projects"]}
    # Two scans at once (the 30-minute timer and a manual Scan, or two copies of the app) must not
    # read and write last.json/changes.json interleaved: each would miss the other's update and the
    # same item could come out added in one and removed in the other, confusing the history.
    with open(OUT / ".scan.lock", "a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        log = [history_entry(e) for e in encodable(read_json(log_file, list)) if isinstance(e, dict)]
        last = read_json(last_file)
        if last.get("format") != ID_FORMAT:
            # Older hook ids contain the command text: drop them from the history and skip hooks once.
            for entry in log:
                entry["added"] = without_hooks(entry["added"])
                entry["removed"] = without_hooks(entry["removed"])
        log = [e for e in log if e["added"] or e["removed"] or e.get("found") or e.get("note")]
        if last_file.exists():
            previous = {english_id(str(i)) for i in encodable(as_list(last.get("ids")))}
            compared = current
            if last.get("format") != ID_FORMAT:
                previous, compared = set(without_hooks(previous)), without_hooks(current)
            added, removed = sorted(set(compared) - previous), sorted(previous - set(compared))
            # What a place read for the first time holds (a project just opened, or a folder only a newer
            # scanner reads) was there before: it goes apart, so it doesn't look like an install.
            found = already_there(data, added, places_before(last, projects))
            known = set(found)  # Outside the comprehension, which would build it again for every id.
            added = [i for i in added if i not in known]
            if added or removed or found:
                entry = {"when": data["generated"], "added": added, "removed": removed}
                if found:
                    entry["found"] = found
                log.insert(0, entry)
                log = log[:30]
        else:
            log.insert(0, {"when": data["generated"], "added": [], "removed": [],
                           "note": "First run: baseline saved."})
        sources = sorted(read_places(projects, data["declared_folders"]))
        write_private(last_file, json.dumps({"format": ID_FORMAT, "ids": current, "sources": sources},
                                            ensure_ascii=False))
        write_private(log_file, json.dumps(log, ensure_ascii=False, indent=1))
    return log


def render(data):
    out = OUT / "inventory.json"
    write_private(out, json.dumps(data, ensure_ascii=False))
    return out


def main():
    global OUT
    os.umask(0o077)  # The generated files are private to the user.
    if "--out" in sys.argv:
        OUT = Path(sys.argv[sys.argv.index("--out") + 1]).expanduser().resolve()
        OUT.mkdir(parents=True, exist_ok=True)
    data = encodable(collect())
    data["changes"] = track_changes(data)
    out = render(data)
    total = sum(len(v) for v in data["skills"].values())
    print(f"Skills: {total} · Agents: {len(data['agents'])} · Plugins: {len(data['plugins'])} · "
          f"Hooks: {len(data['hooks'])} · MCP: {len(data['mcp'])}")
    print(f"Generated: {out}")


if __name__ == "__main__":
    main()
