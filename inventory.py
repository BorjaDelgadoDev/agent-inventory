#!/usr/bin/env python3
"""Scans this machine and writes inventory.json with what is installed for each coding agent.

Usage: python3 inventory.py [--out DIR]
--out writes the generated files to DIR (default: next to this script).
Read-only. Runs nothing it scans except `<tool> --version`.
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlparse

HOME = Path.home()
HERE = Path(__file__).resolve().parent
OUT = HERE
ID_FORMAT = 2  # Bump when the ids compared between scans change.
CLAUDE = HOME / ".claude"

SKILL_HOSTS = [
    ("Claude Code", CLAUDE / "skills", ["claude"]),
    ("Cursor", HOME / ".cursor" / "skills", ["cursor"]),
    ("Cursor (built-in)", HOME / ".cursor" / "skills-cursor", ["cursor"]),
    ("Gemini CLI", HOME / ".gemini" / "skills", ["gemini"]),
    ("OpenCode", HOME / ".config" / "opencode" / "skills", ["opencode"]),
    ("Shared folder ~/.agents", HOME / ".agents" / "skills", []),
    ("GitHub Copilot", HOME / ".copilot" / "skills", []),
    ("Codex", HOME / ".codex" / "skills", ["codex"]),
    ("Junie", HOME / ".junie" / "skills", []),
]

TOOLS = [
    "claude", "gemini", "opencode", "codex", "cursor", "mobiai", "android",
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
    "Claude.app", "Cursor.app", "Android Studio.app", "Windsurf.app", "Zed.app",
    "Warp.app", "Ghostty.app", "iTerm.app", "Visual Studio Code.app",
    "IntelliJ IDEA.app", "IntelliJ IDEA CE.app", "Xcode.app", "Docker.app",
]
# Folders whose subfolders are projects. Override with AGENT_INVENTORY_PROJECTS (":"-separated).
PROJECT_ROOTS = [Path(x).expanduser() for x in os.environ["AGENT_INVENTORY_PROJECTS"].split(":") if x] \
    if os.environ.get("AGENT_INVENTORY_PROJECTS") else [
        HOME / n for n in ("AndroidStudioProjects", "IdeaProjects", "Projects", "dev", "code", "src")]


def read_json(path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def frontmatter(path):
    try:
        text = Path(path).read_text(encoding="utf-8", errors="replace")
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
        return hashlib.sha1(Path(path).read_bytes()).hexdigest()[:8]
    except OSError:
        return ""


def find_duplicates(skills):
    groups = {}
    for host, items in skills.items():
        for s in items:
            groups.setdefault(s["name"].lower(), []).append({
                "where": host if not s["origin"].startswith("project") else s["origin"],
                "origin": s["origin"], "hash": s["hash"], "modified": s["modified"], "path": s["path"],
            })
    out = []
    for name, places in sorted(groups.items()):
        if len(places) > 1:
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
    if root.is_dir():
        for sk in root.rglob("SKILL.md"):
            origins[sk.parent.name] = "Google (via MobiAI)" if "/google/" in str(sk) else "MobiAI"
    return origins


def scan_skills(root, origins, source=None):
    items = []
    if not root.is_dir():
        return items
    for d in sorted(root.iterdir()):
        sk = d / "SKILL.md"
        if d.name.startswith(".") or not sk.exists():
            continue
        fm = frontmatter(sk)
        name = fm.get("name") or d.name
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
    if not root.is_dir():
        return items
    for f in sorted(root.glob("*.md")):
        fm = frontmatter(f)
        tools = fm.get("tools", "")
        items.append({
            "name": fm.get("name") or f.stem, "source": source,
            "model": fm.get("model", "hereda"), "tools": tools,
            "desc": fm.get("description", ""), "modified": day(f),
        })
    return items


def text_hash(text):
    return hashlib.sha1(str(text).encode("utf-8", "replace")).hexdigest()[:8]


def flatten_hooks(data, source):
    rows = []
    for event, groups in (data.get("hooks") or {}).items():
        for g in groups if isinstance(groups, list) else []:
            for h in g.get("hooks", []):
                rows.append({
                    "event": event, "matcher": g.get("matcher", ""),
                    "type": h.get("type", ""),
                    # Never the text: it can carry tokens. The hash is enough to notice changes.
                    "hash": text_hash(h.get("command") or h.get("prompt") or ""),
                    "source": source,
                })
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


def program_name(command):
    """Program only: some configs put the arguments, secrets included, in the same string."""
    command = str(command)
    if not os.path.exists(command):
        command = (command.split() or [""])[0]
        if "=" in command:  # A variable set in front of the program, such as API_KEY=... server
            return ""
    return Path(command).name


def mcp_rows(servers, source):
    rows = []
    for name, cfg in (servers or {}).items():
        cfg = cfg if isinstance(cfg, dict) else {}
        kind = cfg.get("type") or ("stdio" if "command" in cfg else "http" if "url" in cfg else "?")
        if "command" in cfg:
            target = program_name(cfg["command"])
        elif "url" in cfg:
            target = urlparse(safe_url(cfg["url"])).netloc
        else:
            target = ""
        rows.append({"name": name, "type": kind, "target": target,
                     "env_vars": len(cfg.get("env") or {}), "source": source})
    return rows


def scan_plugins(settings_enabled):
    data = read_json(CLAUDE / "plugins" / "installed_plugins.json").get("plugins", {})
    plugins, skills, agents, commands, hooks, mcps = [], [], [], [], [], []
    for key, entries in data.items():
        for e in entries if isinstance(entries, list) else []:
            path = Path(e.get("installPath", ""))
            enabled = settings_enabled.get(key)
            label = f"plugin: {key.split('@')[0]}"
            manifest = read_json(path / ".claude-plugin" / "plugin.json")
            parts = [k for k in ("lspServers", "mcpServers", "hooks") if k in manifest]
            if (path / ".lsp.json").exists():
                parts.append("lspServers")
            p_skills = scan_skills(path / "skills", {}, label)
            p_agents = scan_md_dir(path / "agents", label)
            p_cmds = scan_md_dir(path / "commands", label)
            p_hooks = flatten_hooks(read_json(path / "hooks" / "hooks.json"), label)
            p_mcp = mcp_rows(read_json(path / ".mcp.json").get("mcpServers"), label)
            for lst, extra in ((p_skills, skills), (p_agents, agents), (p_cmds, commands),
                               (p_hooks, hooks), (p_mcp, mcps)):
                extra.extend(lst)
            plugins.append({
                "name": key, "version": e.get("version", ""), "scope": e.get("scope", ""),
                "enabled": "yes" if enabled else ("no" if enabled is False else "not set"),
                "installed": (e.get("installedAt") or "")[:10],
                "skills": len(p_skills), "agents": len(p_agents), "commands": len(p_cmds),
                "hooks": len(p_hooks), "mcp": len(p_mcp),
                "other": ", ".join(parts),
            })
    return plugins, skills, agents, commands, hooks, mcps


def scan_marketplaces(settings):
    rows = []
    for name, m in read_json(CLAUDE / "plugins" / "known_marketplaces.json").items():
        src = m.get("source", {})
        rows.append({"name": name, "repo": src.get("repo") or safe_url(src.get("url", "")),
                     "updated": (m.get("lastUpdated") or "")[:10]})
    known = {r["name"] for r in rows}
    for name, m in (settings.get("extraKnownMarketplaces") or {}).items():
        if name not in known:
            src = m.get("source", {})
            rows.append({"name": name, "repo": src.get("repo", ""), "updated": "settings only"})
    return rows


def search_path():
    """PATH plus INSTALL_DIRS, with system folders last so user installs win over the macOS ones."""
    current = [d for d in os.environ.get("PATH", "").split(os.pathsep) if d]
    # Relative entries are dropped so nothing is run from whatever folder the scan starts in.
    dirs = [d for d in current if os.path.isabs(d) and d not in SYSTEM_DIRS] + [str(d) for d in INSTALL_DIRS] + SYSTEM_DIRS
    return os.pathsep.join(dict.fromkeys(dirs))


def tool_version(binary, path):
    try:
        # Scripts such as npm need the same PATH to find their interpreter.
        out = subprocess.run([binary, "--version"], capture_output=True, text=True,
                             timeout=4, stdin=subprocess.DEVNULL, env={**os.environ, "PATH": path})
        line = (out.stdout or out.stderr).strip().splitlines()
        return line[0][:80] if line else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def scan_tools():
    rows = []
    dirs = search_path()
    for t in TOOLS:
        path = shutil.which(t, path=dirs)
        rows.append({"name": t, "installed": bool(path), "path": path or "",
                     "version": tool_version(path, dirs) if path else ""})
    apps = []
    for a in APPS:
        for base in (Path("/Applications"), HOME / "Applications"):
            if (base / a).exists():
                apps.append({"name": a[:-4], "path": str(base / a)})
                break
    return rows, apps


def scan_projects(origins):
    rows, skills, agents, hooks, mcps = [], [], [], [], []
    for root in PROJECT_ROOTS:
        if not root.is_dir():
            continue
        for p in sorted(root.iterdir()):
            if not p.is_dir() or p.name.startswith("."):
                continue
            c = p / ".claude"
            label = p.name
            p_sk = scan_skills(c / "skills", origins, f"project: {label}")
            p_ag = scan_md_dir(c / "agents", f"project: {label}")
            p_cmd = scan_md_dir(c / "commands", f"project: {label}")
            p_hk = []
            for f in ("settings.json", "settings.local.json"):
                p_hk += flatten_hooks(read_json(c / f), f"project: {label}")
            p_mcp = mcp_rows(read_json(p / ".mcp.json").get("mcpServers"), f"project: {label}")
            wt = c / "worktrees"
            n_wt = len([x for x in wt.iterdir() if x.is_dir()]) if wt.is_dir() else 0
            doc = [n for n in ("CLAUDE.md", "AGENTS.md") if (p / n).exists()]
            skills += p_sk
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
    origins = catalog_origins()
    settings = read_json(CLAUDE / "settings.json")
    local = read_json(CLAUDE / "settings.local.json")
    enabled = dict(settings.get("enabledPlugins") or {})
    enabled.update(local.get("enabledPlugins") or {})

    plugins, p_skills, p_agents, p_cmds, p_hooks, p_mcp = scan_plugins(enabled)
    proj_rows, pr_skills, pr_agents, pr_hooks, pr_mcp = scan_projects(origins)

    skills = {}
    for label, root, _ in SKILL_HOSTS:
        skills[label] = scan_skills(root, origins)
    skills["Claude Code"] += p_skills
    for s in pr_skills:
        skills.setdefault("Claude Code · projects", []).append(s)

    user_agents = scan_md_dir(CLAUDE / "agents", "usuario")
    agents = user_agents + p_agents + pr_agents

    hooks = (flatten_hooks(settings, "settings.json") + flatten_hooks(local, "settings.local.json")
             + p_hooks + pr_hooks)

    claude_json = read_json(HOME / ".claude.json")
    mcps = (mcp_rows(claude_json.get("mcpServers"), "~/.claude.json")
            + mcp_rows(read_json(CLAUDE / "mcp.json").get("mcpServers"), "~/.claude/mcp.json")
            + mcp_rows(read_json(CLAUDE / "claude_desktop_config.json").get("mcpServers"),
                       "~/.claude/claude_desktop_config.json")
            + mcp_rows(read_json(HOME / "Library/Application Support/Claude/claude_desktop_config.json")
                       .get("mcpServers"), "desktop app")
            + p_mcp + pr_mcp)
    for path, proj in (claude_json.get("projects") or {}).items():
        mcps += mcp_rows(proj.get("mcpServers"), f"~/.claude.json · {Path(path).name}")

    tools, apps = scan_tools()
    perms = settings.get("permissions") or {}
    config = {
        "model": settings.get("model", "(default)"),
        "skillListingBudgetFraction": settings.get("skillListingBudgetFraction", "(default 0.01)"),
        "permissions_allow": len(perms.get("allow", [])) + len((local.get("permissions") or {}).get("allow", [])),
        "permissions_deny": len(perms.get("deny", [])),
        "settings_keys": sorted(settings.keys()),
        "env": sorted((settings.get("env") or {}).keys()),
    }
    return {
        "generated": time.strftime("%Y-%m-%d %H:%M"),
        "config": config, "skills": skills, "agents": agents, "commands":
        scan_md_dir(CLAUDE / "commands", "usuario") + p_cmds, "plugins": plugins,
        "marketplaces": scan_marketplaces(settings), "hooks": hooks, "mcp": mcps,
        "tools": tools, "apps": apps, "projects": proj_rows,
        "duplicates": find_duplicates(skills),
    }


def ids(data):
    out = set()
    for host, items in data["skills"].items():
        out |= {f"Skill · {host} · {s['name']}" for s in items}
    out |= {f"Agent · {a['source']} · {a['name']}" for a in data["agents"]}
    out |= {f"Command · {c['source']} · {c['name']}" for c in data["commands"]}
    out |= {f"Plugin · {p['name']}" for p in data["plugins"]}
    out |= {f"Hook · {h['source']} · {h['event']} · {h['matcher']} · {h['hash']}" for h in data["hooks"]}
    out |= {f"MCP · {m['source']} · {m['name']}" for m in data["mcp"]}
    out |= {f"Tool · {t['name']}" for t in data["tools"] if t["installed"]}
    out |= {f"App · {a['name']}" for a in data["apps"]}
    return out


def write_private(path, text):
    path.write_text(text, encoding="utf-8")
    path.chmod(0o600)  # The umask does not change files that already existed.


def without_hooks(items):
    return [i for i in items if not str(i).startswith("Hook · ")]


def track_changes(data):
    last_file, log_file = OUT / "last.json", OUT / "changes.json"
    current = sorted(ids(data))
    log = read_json(log_file) if log_file.exists() else []
    log = log if isinstance(log, list) else []
    last = read_json(last_file)
    if last.get("format") != ID_FORMAT:
        # Older hook ids contain the command text: drop them from the history and skip hooks once.
        for entry in log:
            entry["added"] = without_hooks(entry.get("added", []))
            entry["removed"] = without_hooks(entry.get("removed", []))
        log = [e for e in log if e["added"] or e["removed"] or e.get("note")]
    if last_file.exists():
        previous = set(last.get("ids", []))
        compared = current
        if last.get("format") != ID_FORMAT:
            previous, compared = set(without_hooks(previous)), without_hooks(current)
        added, removed = sorted(set(compared) - previous), sorted(previous - set(compared))
        if added or removed:
            log.insert(0, {"when": data["generated"], "added": added, "removed": removed})
            log = log[:30]
    else:
        log.insert(0, {"when": data["generated"], "added": [], "removed": [],
                       "note": "First run: baseline saved."})
    write_private(last_file, json.dumps({"format": ID_FORMAT, "ids": current}, ensure_ascii=False))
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
    data = collect()
    data["changes"] = track_changes(data)
    out = render(data)
    total = sum(len(v) for v in data["skills"].values())
    print(f"Skills: {total} · Agents: {len(data['agents'])} · Plugins: {len(data['plugins'])} · "
          f"Hooks: {len(data['hooks'])} · MCP: {len(data['mcp'])}")
    print(f"Generated: {out}")


if __name__ == "__main__":
    main()
