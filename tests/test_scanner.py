"""Runs the scanner against a fake home folder. Run: python3 -m unittest discover -s tests"""
import importlib.util
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCANNER = Path(__file__).resolve().parent.parent / "inventory.py"

# Every value containing LEAK is a fake secret that must never reach the generated files.
FIXTURE = {
    ".claude.json": {"mcpServers": {
        "url": {"url": "https://user:LEAK_userinfo@host.example/LEAK_path?key=LEAK_query"},
        "inline": {"command": "npx -y server --token=LEAK_inline"},
        "prefixed": {"command": "API_KEY=LEAK_prefix server"},
        "split": {"command": "srv", "args": ["LEAK_args"], "env": {"KEY": "LEAK_env"}},
        "header": {"url": "https://h.example", "headers": {"Authorization": "LEAK_header"}},
    }},
    ".cursor/mcp.json": {"mcpServers": {
        "cursor": {"type": "stdio", "command": "srv", "args": ["LEAK_c_args"], "env": {"K": "LEAK_c_env"}}}},
    ".cursor/hooks.json": {"version": 1, "hooks": {"stop": [{"command": "notify --token LEAK_c_hook"}]}},
    ".gemini/settings.json": {"apiKey": "LEAK_g_key", "mcpServers": {
        "gemini": {"httpUrl": "https://u:LEAK_g_user@g.example/LEAK_g_path", "headers": {"X": "LEAK_g_header"}}}},
    ".config/opencode/opencode.json": {"provider": {"key": "LEAK_o_key"}, "mcp": {"servers": {
        "opencode": {"type": "local", "command": ["npx", "--token=LEAK_o_arg"], "environment": {"K": "LEAK_o_env"}}}}},
    ".claude/settings.json": {
        "env": {"TOKEN": "LEAK_settings_env"},
        "hooks": {"Stop": [{"hooks": [
            {"type": "command", "command": "curl -H 'Authorization: Bearer LEAK_hook' https://x.example"},
            {"type": "prompt", "prompt": "The password is LEAK_prompt"},
        ]}]},
    },
    ".claude/plugins/known_marketplaces.json": {
        "market": {"source": {"url": "https://oauth2:LEAK_market@git.example/repo.git"}},
        "scp": {"source": {"url": "oauth2:LEAK_scp@git.example:org/repo.git"}},
    },
}


def scan(home, out):
    subprocess.run([sys.executable, "-I", str(SCANNER), "--out", str(out)],
                   env={"HOME": str(home), "PATH": "/usr/bin:/bin"}, check=True, capture_output=True)


class ScannerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        home = Path(cls.tmp.name)
        for name, content in FIXTURE.items():
            path = home / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(content), encoding="utf-8")
        cls.out = home / "out"
        scan(home, cls.out)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_reads_the_fixture(self):
        data = json.loads((self.out / "inventory.json").read_text(encoding="utf-8"))
        self.assertEqual({"url", "inline", "prefixed", "split", "header", "cursor", "gemini", "opencode"},
                         {m["name"] for m in data["mcp"]})
        self.assertEqual(3, len(data["hooks"]))
        self.assertEqual({"https://git.example/repo.git", "git.example:org/repo.git"},
                         {m["repo"] for m in data["marketplaces"]})

    def test_no_secret_is_written(self):
        for path in self.out.iterdir():
            with self.subTest(path.name):
                self.assertNotIn("LEAK", path.read_text(encoding="utf-8"))

    def test_files_are_private(self):
        for path in self.out.iterdir():
            with self.subTest(path.name):
                self.assertEqual(0, os.stat(path).st_mode & 0o077)


class UpgradeTest(unittest.TestCase):
    def test_old_hook_commands_are_removed_and_files_made_private(self):
        old_id = "Hook · settings.json · Stop · curl LEAK_old"
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "out"
            out.mkdir()
            (out / "last.json").write_text(json.dumps({"ids": [old_id, "Tool · gone"]}), encoding="utf-8")
            (out / "changes.json").write_text(json.dumps(
                [{"when": "2026-01-01 00:00", "added": [old_id], "removed": []}]), encoding="utf-8")
            for path in out.iterdir():
                path.chmod(0o644)
            scan(tmp, out)
            log = (out / "changes.json").read_text(encoding="utf-8")
            self.assertNotIn("LEAK", log)
            self.assertIn("Tool · gone", log)
            for path in out.iterdir():
                self.assertEqual(0, os.stat(path).st_mode & 0o077, path.name)


class MalformedConfigTest(unittest.TestCase):
    """A cloned project or a broken file must never stop the scan."""

    FILES = ("projects/repo/.mcp.json", "projects/repo/.claude/settings.json", ".claude.json",
             ".claude/settings.json", ".claude/plugins/installed_plugins.json",
             ".claude/plugins/known_marketplaces.json", "out/last.json", "out/changes.json",
             ".cursor/mcp.json", ".gemini/settings.json", ".config/opencode/opencode.json",
             ".cursor/hooks.json", ".gemini/config/hooks.json", ".gemini/antigravity-cli/settings.json",
             "projects/repo/.cursor/hooks.json", "projects/repo/.agents/hooks.json",
             "projects/repo/.cursor/mcp.json", "projects/repo/.gemini/settings.json", "projects/repo/opencode.jsonc")
    SHAPES = (
        [], [1], "text", 5, None,
        {"mcpServers": [1], "hooks": [1], "plugins": [1], "projects": [1], "enabledPlugins": [1],
         "permissions": [1], "env": 5, "mcp": [1], "extraKnownMarketplaces": [1], "ids": 5},
        {"mcpServers": {"a": {"env": 5, "type": 1}, "b": 1}, "hooks": {"Stop": [1, {"hooks": 5}, {"hooks": [1]}]},
         "plugins": {"p": [1, {"installPath": 5, "installedAt": 5}]}, "projects": {"x": 1},
         "permissions": {"allow": 5, "deny": 5}, "extraKnownMarketplaces": {"m": 1, "n": {"source": 1}},
         "ids": [{}], "mcp": {"servers": {"a": 1, "b": {"command": []}, "c": {"command": [5], "environment": 5}}}},
    )

    def test_scan_survives_unexpected_json_shapes(self):
        # Every file gets the same shape at once: one scan per file and shape would take minutes.
        for shape in self.SHAPES:
            with self.subTest(shape=shape), tempfile.TemporaryDirectory() as tmp:
                for name in self.FILES:
                    path = Path(tmp) / name
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text(json.dumps(shape), encoding="utf-8")
                result = subprocess.run(
                    [sys.executable, "-I", str(SCANNER), "--out", str(Path(tmp) / "out")],
                    env={"HOME": tmp, "PATH": "/usr/bin:/bin", "AGENT_INVENTORY_PROJECTS": f"{tmp}/projects"},
                    capture_output=True, text=True)
                self.assertEqual(0, result.returncode, result.stderr[-300:])


class HostileProjectTest(unittest.TestCase):
    """Values of the right type whose content could still stop the scan."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.out = self.home / "out"
        self.repo = self.home / "projects" / "repo"
        (self.repo / ".claude").mkdir(parents=True)

    def write(self, name, content):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content if isinstance(content, str) else json.dumps(content), encoding="utf-8")

    def run_scan(self):
        result = subprocess.run(
            [sys.executable, "-I", str(SCANNER), "--out", str(self.out)],
            env={"HOME": str(self.home), "PATH": "/usr/bin:/bin",
                 "AGENT_INVENTORY_PROJECTS": str(self.repo.parent)},
            capture_output=True, text=True, timeout=30)
        self.assertEqual(0, result.returncode, result.stderr[-300:])
        return json.loads((self.out / "inventory.json").read_text(encoding="utf-8"))

    def test_malformed_url(self):
        self.write("projects/repo/.mcp.json", {"mcpServers": {"bad": {"url": "x@//["}}})
        self.assertEqual([""], [m["target"] for m in self.run_scan()["mcp"]])

    def test_lone_surrogates_keep_ids_stable(self):
        self.write("projects/repo/.mcp.json", {"mcpServers": {"\ud800": {"command": "\udfff"}}})
        self.write("projects/repo/.claude/settings.json",
                   {"hooks": {"Stop": [{"matcher": "\ud800", "hooks": [{"command": "x"}]}]}})
        self.run_scan()
        self.assertEqual(1, len(self.run_scan()["changes"]))  # Only the first run entry.

    def test_very_deep_nesting(self):
        self.write("projects/repo/.mcp.json", "[" * 100000 + "]" * 100000)
        self.run_scan()

    def test_unclosed_string_full_of_quotes(self):
        self.write("projects/repo/opencode.json", '"' + '\\"' * 500000)
        self.write("projects/repo/.mcp.json", {"mcpServers": {"kept": {"command": "x"}}})
        self.assertEqual(["kept"], [m["name"] for m in self.run_scan()["mcp"]])

    def test_huge_numbers(self):
        # Files that go through read_json and read_jsonc.
        huge = '{"n": ' + "1" * 5000000 + "}"
        for name in (".mcp.json", ".claude/settings.json", ".claude/settings.local.json",
                     ".cursor/mcp.json", ".gemini/settings.json", "opencode.json"):
            self.write(f"projects/repo/{name}", huge)
        self.write("projects/repo/opencode.jsonc", {"mcp": {"kept": {"command": ["x"], "timeout": 5000}}})
        self.assertEqual(["kept"], [m["name"] for m in self.run_scan()["mcp"]])

    def test_new_project_with_many_servers(self):
        self.run_scan()  # Only a second scan compares ids.
        self.write("projects/new/.mcp.json", {"mcpServers": {f"s{n}": {} for n in range(50000)}})
        latest = self.run_scan()["changes"][0]
        self.assertEqual((0, 50000), (len(latest["added"]), len(latest["found"])))

    def test_long_hook_texts_are_not_repeated_in_full(self):
        def config(end):
            return {"hooks": {event * 100000: [{"matcher": "m" * 100000 + end, "hooks": [{}] * 200}]
                              for event in "ab"}}
        self.write("projects/repo/.claude/settings.json", config("x"))
        self.assertEqual(400, len(self.run_scan()["hooks"]))
        self.assertLess((self.out / "inventory.json").stat().st_size, 2000000)
        # A change in the part that was cut still counts as one.
        self.write("projects/repo/.claude/settings.json", config("y"))
        latest = self.run_scan()["changes"][0]
        self.assertEqual((2, 2), (len(latest["added"]), len(latest["removed"])))

    def test_links_to_devices_and_too_long_names(self):
        (self.repo / ".mcp.json").symlink_to("/dev/zero")
        (self.repo / "CLAUDE.md").symlink_to("x" * 300)
        (self.repo / "AGENTS.md").write_text("", encoding="utf-8")
        self.write(".claude/plugins/installed_plugins.json",
                   {"plugins": {"p@m": [{"installPath": "/" + "x" * 300}]}})
        data = self.run_scan()
        self.assertEqual(["AGENTS.md"], [p["docs"] for p in data["projects"]])
        self.assertEqual(["p@m"], [p["name"] for p in data["plugins"]])

    def test_unreadable_folder(self):
        locked = self.repo / ".claude" / "skills"
        locked.mkdir()
        locked.chmod(0)
        self.addCleanup(locked.chmod, 0o700)
        self.assertEqual(["repo"], [p["name"] for p in self.run_scan()["projects"]])

    def test_bad_history_entries_are_repaired(self):
        self.write("out/last.json", {"format": 2, "ids": []})
        self.write("out/changes.json", [{"added": 5}, {"when": 1, "added": [2], "removed": "x", "note": 3}])
        for entry in self.run_scan()["changes"]:
            self.assertIsInstance(entry["when"], str)
            for key in ("added", "removed"):
                self.assertTrue(all(isinstance(i, str) for i in entry[key]))


class SkillSourcesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def skill(self, folder, name):
        path = self.home / folder / name / "SKILL.md"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"---\nname: {name}\ndescription: test\n---\n", encoding="utf-8")

    def scan(self):
        scan(self.home, self.home / "out")
        return json.loads((self.home / "out" / "inventory.json").read_text(encoding="utf-8"))

    def test_projects_come_from_claude_json_wherever_they_are(self):
        work = self.home / "Somewhere" / "app"
        worktree = work / ".claude" / "worktrees" / "wt"
        self.skill("Somewhere/app/.claude/skills", "in-project")
        self.skill("Somewhere/app/.claude/worktrees/wt/.claude/skills", "in-worktree")
        self.skill(".claude/skills", "global")
        projects = {str(work): {}, str(worktree): {}, str(self.home): {}, str(self.home / "gone"): {},
                    "relative/path": {}, "bad\u0000path": {}}
        (self.home / ".claude.json").write_text(json.dumps({"projects": projects}), encoding="utf-8")
        data = self.scan()
        self.assertEqual(["app"], [p["name"] for p in data["projects"]])
        self.assertEqual(["in-project"], [s["name"] for s in data["skills"]["Claude Code · projects"]])
        self.assertEqual(["global"], [s["name"] for s in data["skills"]["Claude Code"]])

    def test_duplicates_carry_each_copy_tokens(self):
        work = self.home / "Somewhere" / "app"
        self.skill("Somewhere/app/.claude/skills", "same")
        self.skill(".claude/skills", "same")
        (self.home / ".claude.json").write_text(json.dumps({"projects": {str(work): {}}}), encoding="utf-8")
        [group] = self.scan()["duplicates"]
        self.assertEqual({"Claude Code": 2, "project: app · .claude/skills": 2},
                         {p["where"]: p["tokens"] for p in group["places"]})

    def open_project(self, name="app"):
        work = self.home / "Somewhere" / name
        work.mkdir(parents=True, exist_ok=True)
        (self.home / ".claude.json").write_text(json.dumps({"projects": {str(work): {}}}), encoding="utf-8")
        return work

    def test_claude_code_uses_the_personal_copy_and_ignores_the_project_one(self):
        self.open_project()
        self.skill(".claude/skills", "same")
        self.skill("Somewhere/app/.claude/skills", "same")
        [clash] = self.scan()["clashes"]
        self.assertEqual(("Claude Code", "app", "ignored"), (clash["agent"], clash["project"], clash["outcome"]))
        self.assertEqual([("~/.claude/skills", True), (".claude/skills", False)],
                         [(c["folder"], c["used"]) for c in clash["copies"]])

    def test_a_linked_folder_is_one_copy_not_a_clash(self):
        work = self.open_project()
        self.skill("Somewhere/app/.agents/skills", "shared")
        (work / ".claude").mkdir()
        (work / ".claude" / "skills").symlink_to("../.agents/skills")
        (self.home / ".cursor").mkdir()  # Cursor reads both folders.
        data = self.scan()
        self.assertEqual([], data["clashes"])
        self.assertEqual([], data["duplicates"])

    def test_folders_each_agent_reads_are_listed(self):
        data = self.scan()
        reads = data["reads"]
        self.assertEqual(["Cursor", "Cursor CLI", "Grok Build CLI"], data["claude_agents_readers"])
        self.assertIn("Claude Code", reads["OpenCode"])
        self.assertNotIn("Claude Code", reads["Gemini CLI"])

    def program(self, path, output):
        file = self.home / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(f"#!/bin/sh\necho '{output}'\n", encoding="utf-8")
        file.chmod(0o755)

    def install_cursor_cli(self):
        self.program(".local/bin/cursor-agent", "2026.12.29-c9d2c23")

    def install_grok_cli(self, *names):
        """As its installer does: links to ~/.grok/bin/agent-host, which links to the download."""
        self.program(".grok/downloads/agent-host-0.2.1", "grok 0.2.1 (abc123)")
        (self.home / ".grok/bin").mkdir()
        (self.home / ".grok/bin/agent-host").symlink_to("../downloads/agent-host-0.2.1")
        (self.home / ".local/bin").mkdir(parents=True, exist_ok=True)
        for name in names:
            (self.home / ".local/bin" / name).symlink_to(self.home / ".grok/bin/agent-host")

    def versions(self):
        return {t["name"]: t["version"] for t in self.scan()["tools"]
                if t["installed"] and t["name"] in ("cursor", "cursor-agent", "grok")}

    def test_a_new_grok_cli_is_not_cursor_cli(self):
        self.install_grok_cli("grok", "agent", "cursor-agent")
        self.assertEqual({"grok": "grok 0.2.1 (abc123)"}, self.versions())

    def test_cursor_cli_that_switched_to_grok_counts_as_grok(self):
        self.install_cursor_cli()
        self.program(".local/bin/cursor", "excluding the current shim")
        self.program(".local/bin/grok", "another program")
        self.assertEqual({"cursor-agent": "2026.12.29-c9d2c23"}, self.versions())
        self.install_grok_cli("agent")
        both = {"cursor-agent": "2026.12.29-c9d2c23", "grok": "grok 0.2.1 (abc123)"}
        self.assertEqual(both, self.versions())  # Installed apart: Cursor's command still runs Cursor.
        (self.home / ".cursor").mkdir(exist_ok=True)
        (self.home / ".cursor/grok-switch.json").write_text('{"schema": 1, "state": "active"}', encoding="utf-8")
        self.assertEqual({"grok": "grok 0.2.1 (abc123)"}, self.versions())

    def test_grok_cli_files_are_its_own(self):
        self.open_project()
        self.install_grok_cli("grok")
        self.skill(".grok/skills", "same")
        self.skill("Somewhere/app/.grok/skills", "same")
        self.skill(".grok/bundled/skills", "goal")
        self.skill(".cursor/skills-cursor", "goal")
        for folder in (".grok/agents", "Somewhere/app/.grok/agents"):
            (self.home / folder).mkdir()
            (self.home / folder / "a.md").write_text("---\nname: a\n---\n", encoding="utf-8")
        data = self.scan()
        [clash] = data["clashes"]
        self.assertEqual(("Grok Build CLI", [(".grok/skills", True), ("~/.grok/skills", False)]),
                         (clash["agent"], [(c["folder"], c["used"]) for c in clash["copies"]]))
        self.assertEqual(["same"], [d["name"] for d in data["duplicates"]])  # Not the built-in "goal".
        self.assertEqual("Grok Build CLI", data["skills"]["Grok Build CLI (built-in)"][0]["origin"])
        self.assertEqual([("Grok Build CLI", "~/.grok/agents"), ("Grok Build CLI", "project: app · .grok/agents")],
                         [(a["agent"], a["source"]) for a in data["agents"]])

    def test_cursor_cli_counts_only_if_its_command_is_installed(self):
        self.open_project()
        self.skill(".cursor/skills", "same")
        self.skill("Somewhere/app/.claude/skills", "same")
        self.assertEqual({"Cursor"}, {c["agent"] for c in self.scan()["clashes"]})
        self.install_cursor_cli()
        data = self.scan()
        self.assertEqual({"Cursor", "Cursor CLI"}, {c["agent"] for c in data["clashes"]})
        [tool] = [t for t in data["tools"] if t["name"] == "cursor-agent"]
        self.assertEqual((True, "2026.12.29-c9d2c23"), (tool["installed"], tool["version"]))
        self.assertEqual(["Tool · cursor-agent"], data["changes"][0]["added"])

    def test_the_editors_cursor_is_found_behind_the_cli_script(self):
        self.program(".local/bin/cursor", "excluding the current shim")
        self.program(".volta/bin/cursor", "3.1.0")  # A folder that is searched later.
        self.assertEqual({"cursor": "3.1.0"}, self.versions())

    def test_updating_only_hides_the_tools_that_are_new_to_the_scanner(self):
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        data["sources"] = [s for s in data["sources"] if not s.startswith("tool: ")]
        last.write_text(json.dumps(data), encoding="utf-8")
        self.install_cursor_cli()
        self.program(".local/bin/mobiai", "1.0")
        latest = self.scan()["changes"][0]
        self.assertEqual((["Tool · mobiai"], ["Tool · cursor-agent"]), (latest["added"], latest.get("found")))

    def test_plugin_rows_name_their_plugin_once(self):
        entries = {}
        for key, scopes in (("p@one", 2), ("p@two", 1)):
            folder = f".claude/plugins/cache/{key}"
            self.skill(f"{folder}/skills", key[2:])
            entries[key] = [{"installPath": str(self.home / folder)}] * scopes
        (self.home / ".claude/plugins/installed_plugins.json").write_text(json.dumps({"plugins": entries}), encoding="utf-8")
        self.assertEqual([("one", "p@one"), ("one", None), ("two", "p@two")],
                         [(s["name"], s.get("plugin")) for s in self.scan()["skills"]["Claude Code"]])

    def test_a_tool_only_a_newer_scanner_looks_for_is_not_an_install(self):
        self.install_cursor_cli()
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        data["sources"].remove("tool: cursor-agent")
        data["ids"].remove("Tool · cursor-agent")
        last.write_text(json.dumps(data), encoding="utf-8")
        latest = self.scan()["changes"][0]
        self.assertEqual(([], ["Tool · cursor-agent"]), (latest["added"], latest.get("found")))

    def test_codex_loads_both_copies(self):
        self.open_project()
        (self.home / ".codex").mkdir()
        self.skill(".agents/skills", "same")
        self.skill("Somewhere/app/.agents/skills", "same")
        [clash] = self.scan()["clashes"]
        self.assertEqual(("Codex", "loaded_twice", 2), (clash["agent"], clash["outcome"], clash["extra_tokens"]))

    def open_projects(self, *names):
        projects = {str(self.home / "Somewhere" / n): {} for n in names}
        (self.home / ".claude.json").write_text(json.dumps({"projects": projects}), encoding="utf-8")

    def test_projects_with_the_same_folder_name_do_not_clash(self):
        (self.home / ".codex").mkdir()
        self.skill("Somewhere/x/app/.agents/skills", "same")
        self.skill("Somewhere/y/app/.agents/skills", "same")
        self.open_projects("x/app", "y/app")
        self.assertEqual([], self.scan()["clashes"])
        self.skill(".agents/skills", "same")
        # Only Codex: other agents can look installed here if their CLI creates its folder on --version.
        clashes = [c["project"] for c in self.scan()["clashes"] if c["agent"] == "Codex"]
        self.assertEqual(["x/app", "y/app"], clashes)

    def test_agents_that_are_not_installed_are_left_out(self):
        self.open_project()
        self.skill(".agents/skills", "same")  # Read by Codex, Gemini CLI, Junie... none installed.
        self.skill("Somewhere/app/.agents/skills", "same")
        self.assertEqual([], self.scan()["clashes"])

    def test_built_in_cursor_skills_have_cursor_origin(self):
        self.skill(".cursor/skills-cursor", "shipped")
        self.skill(".cursor/skills", "mine")
        data = self.scan()
        self.assertEqual("Cursor", data["skills"]["Cursor (built-in)"][0]["origin"])
        self.assertEqual("Own or other", data["skills"]["Cursor"][0]["origin"])

    def latest(self):
        change = self.scan()["changes"][0]
        return change["added"], change.get("found", [])

    def test_a_project_just_opened_is_not_an_install(self):
        self.skill(".claude/skills", "global")
        self.skill("Somewhere/a/.claude/skills", "one")
        self.skill("Somewhere/b/.claude/skills", "two")
        agent = self.home / "Somewhere/b/.claude/agents/helper.md"
        agent.parent.mkdir(parents=True)
        agent.write_text("---\nname: helper\n---\n", encoding="utf-8")
        self.open_projects("a")
        self.scan()
        self.open_projects("a", "b")
        self.assertEqual(([], ["Agent · project: b · helper", "Skill · Claude Code · projects · two"]),
                         self.latest())
        self.skill("Somewhere/b/.claude/skills", "three")
        self.skill("Somewhere/b/.cursor/skills", "four")
        self.assertEqual((["Skill · Claude Code · projects · three", "Skill · Cursor · projects · four"], []),
                         self.latest())

    def test_first_skill_of_an_agent_and_plugin_skills_are_installs(self):
        self.scan()
        self.skill(".cursor/skills", "first")
        self.skill("plugin/skills", "from-plugin")
        installed = self.home / ".claude/plugins/installed_plugins.json"
        installed.parent.mkdir(parents=True)
        installed.write_text(json.dumps({"plugins": {"p@m": [{"installPath": str(self.home / "plugin")}]}}),
                             encoding="utf-8")
        self.assertEqual((["Plugin · p@m", "Skill · Claude Code · from-plugin", "Skill · Cursor · first"], []),
                         self.latest())

    def test_upgrade_from_a_scan_without_saved_folders(self):
        self.skill("Projects/old/.claude/skills", "known")
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        del data["sources"]
        last.write_text(json.dumps(data), encoding="utf-8")
        self.skill("Projects/old/.claude/skills", "installed")
        self.skill("Projects/old/.agents/skills", "was-there")
        self.assertEqual((["Skill · Claude Code · projects · installed"],
                          ["Skill · Shared folder .agents · projects · was-there"]), self.latest())


class AgentMcpTest(unittest.TestCase):
    """MCP servers of the agents other than Claude Code, each in its own file and format."""

    setUp, scan = SkillSourcesTest.setUp, SkillSourcesTest.scan

    def write(self, name, text):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text if isinstance(text, str) else json.dumps(text), encoding="utf-8")

    def rows(self):
        return {m["name"]: (m["agent"], m["project"], m["type"], m["target"], m["env_vars"], m["enabled"])
                for m in self.scan()["mcp"]}

    def test_each_agent_and_project(self):
        server = {"command": "/bin/srv", "env": {"A": "1"}}
        self.write(".cursor/mcp.json", {"mcpServers": {"c": server}})
        self.write("Projects/app/.cursor/mcp.json", {"mcpServers": {"cp": {"url": "https://h.example/mcp"}}})
        self.write("Projects/app/.gemini/settings.json", {"mcpServers": {"gp": {"httpUrl": "https://g.example"}}})
        self.write("Projects/app/.mcp.json", {"mcpServers": {"claude": server}})
        self.assertEqual({
            "c": ("Cursor", "", "stdio", "srv", 1, True), "cp": ("Cursor", "app", "http", "h.example", 0, True),
            "gp": ("Gemini CLI", "app", "http", "g.example", 0, True),
            "claude": ("Claude Code", "app", "stdio", "srv", 1, True)}, self.rows())

    def test_opencode_formats(self):
        self.write(".config/opencode/opencode.json",
                   {"mcp": {"old": {"type": "local", "command": ["npx", "x"], "enabled": False}}})
        self.write("Projects/app/opencode.jsonc", """{
            // "commented": out
            "mcp": {"timeout": 5, "mixed": {"command": ["npx"]}, "servers": { /* new place */
                "new": {"type": "remote", "url": "https://o.example//x", "disabled": true,},
            }},
        }""")
        self.assertEqual({"old": ("OpenCode", "", "stdio", "npx", 0, False),
                          "mixed": ("OpenCode", "app", "stdio", "npx", 0, True),
                          "new": ("OpenCode", "app", "http", "o.example", 0, False)}, self.rows())

    def test_servers_a_newer_scanner_finds_are_not_installs(self):
        self.write(".cursor/mcp.json", {"mcpServers": {"before": {"command": "a"}}})
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        data["sources"] = [s for s in data["sources"] if not s.endswith("mcp.json")]
        data["ids"] = [i for i in data["ids"] if not i.startswith("MCP")]
        last.write_text(json.dumps(data), encoding="utf-8")
        latest = self.scan()["changes"][0]
        self.assertEqual(([], ["MCP · ~/.cursor/mcp.json · before"]), (latest["added"], latest.get("found")))
        self.write(".cursor/mcp.json", {"mcpServers": {"before": {"command": "a"}, "later": {"command": "b"}}})
        latest = self.scan()["changes"][0]
        self.assertEqual((["MCP · ~/.cursor/mcp.json · later"], None), (latest["added"], latest.get("found")))


class AgentAgentsTest(unittest.TestCase):
    """Agent definitions of the agents other than Claude Code."""

    setUp, scan, write = SkillSourcesTest.setUp, SkillSourcesTest.scan, AgentMcpTest.write

    def test_each_agent_and_project(self):
        self.write(".claude/agents/mine.md", "---\nname: mine\n---\n")
        self.write(".cursor/agents/c.md", "---\ndescription: Checks\n---\n")
        self.write(".gemini/agents/file.md", "---\nname: g\nmodel: inherit\n---\n")
        self.write(".config/opencode/agents/team/review.md", "---\nmodel: a/b\n---\n")
        self.write("Projects/app/.cursor/agents/p.md", "---\nname: p\n---\n")
        self.write("Projects/app/opencode.json", {"agents": {
            "json": {"description": "D", "system": "token=s3cret"}, "build": {"model": "x"}, "odd": 3}})
        data = self.scan()
        self.assertEqual({
            ("mine", None, "user"), ("c", "Cursor", "~/.cursor/agents"), ("g", "Gemini CLI", "~/.gemini/agents"),
            ("team/review", "OpenCode", "~/.config/opencode/agents"),
            ("p", "Cursor", "project: app · .cursor/agents"), ("json", "OpenCode", "project: app · opencode.json"),
            ("odd", "OpenCode", "project: app · opencode.json"),
        }, {(a["name"], a.get("agent"), a["source"]) for a in data["agents"]})
        self.assertNotIn("s3cret", json.dumps(data))

    def test_antigravity_counts_only_where_it_has_been_run(self):
        self.write("Projects/app/.agents/agents/flat.md", "---\nname: flat\n---\n")
        self.write("Projects/app/.agents/agents/nested/agent.md", "---\ndescription: D\n---\n")
        self.write("Projects/app/.agents/mcp_config.json", {"mcpServers": {"p": {"command": "/bin/srv"}}})
        self.write(".gemini/config/mcp_config.json", {"mcpServers": {
            "g": {"serverUrl": "https://u:s3cret@h.example/s3cret", "headers": {"X": "s3cret"}, "disabled": True}}})
        self.write(".gemini/config/skills/one/SKILL.md", "---\nname: one\n---\n")
        before = self.scan()
        self.assertEqual(([], []), (before["agents"], before["mcp"]))
        self.assertNotIn("Antigravity CLI", before["reads"])

        self.write(".gemini/antigravity-cli/settings.json", {})
        shipped = ".gemini/antigravity-cli/builtin/skills"
        self.write(f"{shipped}/guide/SKILL.md", "---\nname: guide\n---\n")
        for variant in ("swarm", "swarm_sizing"):
            self.write(f"{shipped}/{variant}/SKILL.md", "---\nname: swarm\ndisable-model-invocation: true\n---\n")
        data = self.scan()
        self.assertEqual({("flat", "Antigravity CLI"), ("nested", "Antigravity CLI")},
                         {(a["name"], a["agent"]) for a in data["agents"]})
        self.assertEqual({("p", "app", "srv", True), ("g", "", "h.example", False)},
                         {(m["name"], m["project"], m["target"], m["enabled"]) for m in data["mcp"]})
        self.assertEqual(["one"], [s["name"] for s in data["skills"]["Antigravity CLI (shared)"]])
        self.assertEqual([("guide", "Antigravity CLI"), ("swarm", "Antigravity CLI")],
                         [(s["name"], s["origin"]) for s in data["skills"]["Antigravity CLI (built-in)"]])
        self.assertNotIn("s3cret", json.dumps(data))
        self.assertEqual([], data["changes"][0]["added"])

    def skill(self, folder, name):
        self.write(f"{folder}/{name}/SKILL.md", f"---\nname: {name}\ndescription: token=s3cret\n---\n")

    def test_antigravity_loads_the_skills_a_manifest_names(self):
        self.write(".gemini/antigravity-cli/settings.json", {})
        for name in ("mine", "synced", "kept"):
            self.skill(".claude/skills", name)
        for name in ("wanted", "unwanted", "hidden", "team/deep"):
            self.skill("elsewhere", name)
        self.skill("inherited", "from-parent")
        self.skill("Projects/app/tools/skills", "in-repo")
        self.write(".gemini/config/skills.json", {
            "exclude": ["hidden"],
            "inherits": [{"path": "~/more.json"}],
            "entries": [{"path": "~/.claude/skills", "exclude": ["synced"]},
                        {"path": "../../elsewhere", "include_only": ["wanted", "hidden", "team/deep", "../x"]}]})
        # It inherits the file that inherits it: read once.
        self.write("more.json", {"entries": [{"path": "inherited"}],
                                 "inherits": [{"path": "~/.gemini/config/skills.json"}]})
        self.write("Projects/app/.agents/skills.json", {"entries": [{"path": "tools/skills"}]})
        data = self.scan()
        declared = data["skills"]["Antigravity CLI (declared)"]
        self.assertEqual(["kept", "mine", "wanted", "team/deep", "from-parent"], [s["name"] for s in declared])
        self.assertEqual(["in-repo"], [s["name"] for s in data["skills"]["Antigravity CLI (declared) · projects"]])
        self.assertEqual(1, data["projects"][0]["skills"])

    def test_broken_manifests_do_not_stop_the_scan(self):
        self.write(".gemini/antigravity-cli/settings.json", {})
        for manifest in ([1], {"entries": 5, "inherits": "x", "exclude": 5},
                         {"entries": [1, {"path": 5}, {"path": "\0"}, {"path": "a" * 5000}],
                          "inherits": [{"path": "/dev/zero"}, {"path": "~"}]}):
            with self.subTest(manifest=manifest):
                self.write(".gemini/config/skills.json", manifest)
                self.assertEqual([], self.scan()["skills"]["Antigravity CLI (declared)"])

    def test_declared_skills_are_reported_once_and_not_as_installs_at_first(self):
        self.write(".gemini/antigravity-cli/settings.json", {})
        self.skill(".claude/skills", "mine")
        self.skill("elsewhere", "old")
        self.scan()
        self.write(".gemini/config/skills.json",
                   {"entries": [{"path": "~/.claude/skills"}, {"path": "~/elsewhere"}]})
        latest = self.scan()["changes"][0]
        self.assertEqual(([], ["Skill · Antigravity CLI (declared) · old"]), (latest["added"], latest.get("found")))
        self.skill(".claude/skills", "new")
        self.skill("elsewhere", "other")
        self.assertEqual(["Skill · Antigravity CLI (declared) · other", "Skill · Claude Code · new"],
                         self.scan()["changes"][0]["added"])

    def test_agents_a_newer_scanner_finds_are_not_installs(self):
        self.write(".cursor/agents/before.md", "")
        self.write("Projects/app/.gemini/agents/old.md", "")
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        data["sources"] = [s for s in data["sources"] if not s.endswith("/agents")]
        data["ids"] = [i for i in data["ids"] if not i.startswith("Agent")]
        last.write_text(json.dumps(data), encoding="utf-8")
        latest = self.scan()["changes"][0]
        self.assertEqual(([], ["Agent · project: app · .gemini/agents · old", "Agent · ~/.cursor/agents · before"]),
                         (latest["added"], latest.get("found")))
        self.write(".cursor/agents/later.md", "")
        latest = self.scan()["changes"][0]
        self.assertEqual((["Agent · ~/.cursor/agents · later"], None), (latest["added"], latest.get("found")))


class AgentHooksTest(unittest.TestCase):
    """Hooks of the agents other than Claude Code."""

    setUp, scan, write = SkillSourcesTest.setUp, SkillSourcesTest.scan, AgentMcpTest.write

    ANTIGRAVITY = {
        "lint": {"PostToolUse": [{"matcher": "run_command", "hooks": [{"type": "command", "command": "s3cret"}]}]},
        "off": {"enabled": False, "Stop": [{"command": "s3cret"}]}}

    def test_each_agent_and_project(self):
        self.write(".claude/settings.json", {"hooks": {
            "Stop": [{"hooks": [{"type": "command", "command": "a"}]}, {"command": "Claude Code ignores this one"}]}})
        self.write(".cursor/hooks.json", {"version": 1, "hooks": {
            "preToolUse": [{"command": "s3cret", "matcher": "Shell"}, {"matcher": "nothing to run"}]}})
        self.write("Projects/app/.cursor/hooks.json", {"hooks": {"stop": [{"type": "prompt", "prompt": "s3cret"}]}})
        self.write(".grok/hooks/guard.json", {"hooks": {
            "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "s3cret"}]}]}})
        self.write("Projects/app/.grok/hooks/notify.json", {"hooks": {
            "PostToolUse": [{"hooks": [{"type": "http", "url": "https://s3cret.example/hook"}]}]}})
        self.write(".gemini/config/hooks.json", self.ANTIGRAVITY)
        self.assertEqual({None, "Cursor", "Grok Build CLI"}, {h.get("agent") for h in self.scan()["hooks"]})

        self.write(".gemini/antigravity-cli/settings.json", {})
        self.write("Projects/app/.agents/hooks.json", {"p": {"PreInvocation": [{"command": "x"}]}})
        data = self.scan()
        self.assertEqual({
            (None, "settings.json", "Stop", "", "command", "", None),
            ("Cursor", "~/.cursor/hooks.json", "preToolUse", "Shell", "command", "", True),
            ("Cursor", "project: app · .cursor/hooks.json", "stop", "", "prompt", "app", True),
            ("Grok Build CLI", "~/.grok/hooks/guard.json", "PreToolUse", "Bash", "command", "", True),
            ("Grok Build CLI", "project: app · .grok/hooks/notify.json", "PostToolUse", "", "http", "app", True),
            ("Antigravity CLI", "~/.gemini/config/hooks.json", "PostToolUse", "run_command", "command", "", True),
            ("Antigravity CLI", "~/.gemini/config/hooks.json", "Stop", "", "command", "", False),
            ("Antigravity CLI", "project: app · .agents/hooks.json", "PreInvocation", "", "command", "app", True),
        }, {(h.get("agent"), h["source"], h["event"], h["matcher"], h["type"], h["project"], h.get("enabled"))
            for h in data["hooks"]})
        self.assertEqual(3, data["projects"][0]["hooks"])
        self.assertEqual(["Claude Code", "Cursor", "Antigravity CLI", "Grok Build CLI"], data["covers"]["hooks"])
        self.assertNotIn("s3cret", json.dumps(data))

    def test_hooks_a_newer_scanner_finds_are_not_installs(self):
        self.write(".cursor/hooks.json", {"hooks": {"stop": [{"command": "old"}]}})
        self.write(".grok/hooks/guard.json", {"hooks": {"PreToolUse": [{"hooks": [{"type": "command", "command": "old"}]}]}})
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        data["sources"] = [s for s in data["sources"] if not s.endswith(("hooks.json", ".grok/hooks"))]
        data["ids"] = [i for i in data["ids"] if not i.startswith("Hook")]
        last.write_text(json.dumps(data), encoding="utf-8")
        latest = self.scan()["changes"][0]
        self.assertEqual(([], 2), (latest["added"], len(latest.get("found", []))))
        self.write(".cursor/hooks.json", {"hooks": {"stop": [{"command": "old"}, {"command": "new"}]}})
        latest = self.scan()["changes"][0]
        self.assertEqual((1, None), (len(latest["added"]), latest.get("found")))


class SpanishIdsTest(unittest.TestCase):
    """The first versions wrote some words of the ids in Spanish: updating must not report changes."""

    setUp, scan, write = SkillSourcesTest.setUp, SkillSourcesTest.scan, AgentMcpTest.write

    def test_updating_reports_nothing_and_translates_the_history(self):
        self.write(".claude/agents/mine.md", "---\nname: mine\n---\n")
        self.write(".claude/commands/ship.md", "---\ndescription: d\n---\n")
        self.scan()
        last = self.home / "out" / "last.json"
        data = json.loads(last.read_text(encoding="utf-8"))
        self.assertIn("Agent · user · mine", data["ids"])
        data["ids"] = [i.replace(" · user · ", " · usuario · ") for i in data["ids"]]
        last.write_text(json.dumps(data), encoding="utf-8")
        self.write("out/changes.json", [{
            "when": "2026-12-01 10:00", "added": ["Agente · usuario · mine", "Herramienta · gh"],
            "removed": ["Skill · Claude Code · proyectos · s", "Agente · proyecto: app · a"],
            # A folder that happens to have one of those names stays as it is.
            "found": ["MCP · ~/.claude.json · proyectos · m", "Skill · Claude Code · usuario"]}])
        self.assertEqual([{
            "when": "2026-12-01 10:00", "added": ["Agent · user · mine", "Tool · gh"],
            "removed": ["Skill · Claude Code · projects · s", "Agent · project: app · a"],
            "found": ["MCP · ~/.claude.json · proyectos · m", "Skill · Claude Code · usuario"]}],
            self.scan()["changes"])


class SkillBudgetTest(unittest.TestCase):
    def budget(self, settings):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / ".claude" / "settings.json"
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps(settings), encoding="utf-8")
            scan(tmp, Path(tmp) / "out")
            config = json.loads((Path(tmp) / "out" / "inventory.json").read_text(encoding="utf-8"))["config"]
            return config["context_window"], config["skill_budget_tokens"]

    def test_default_is_one_percent_of_200k(self):
        self.assertEqual((200000, 2000), self.budget({}))

    def test_fraction_and_1m_model(self):
        self.assertEqual((1000000, 20000), self.budget({"model": "opus[1m]", "skillListingBudgetFraction": 0.02}))

    def test_invalid_fraction_falls_back_to_default(self):
        for bad in ("0.5", True, 0, 3, None):
            with self.subTest(bad=bad):
                self.assertEqual((200000, 2000), self.budget({"skillListingBudgetFraction": bad}))

class ToolDetectionTest(unittest.TestCase):
    def test_opencli_is_detected_with_its_version(self):
        with tempfile.TemporaryDirectory() as tmp:
            binary = Path(tmp) / ".local" / "bin" / "opencli"
            binary.parent.mkdir(parents=True)
            binary.write_text("#!/bin/sh\necho 'opencli 2.2.0'\n", encoding="utf-8")
            binary.chmod(0o755)
            scan(tmp, Path(tmp) / "out")
            tools = json.loads((Path(tmp) / "out" / "inventory.json").read_text(encoding="utf-8"))["tools"]
            self.assertIn({"name": "opencli", "installed": True, "path": str(binary), "version": "opencli 2.2.0"},
                          tools)


class AppVersionTest(unittest.TestCase):
    """Called directly: a scan would find the apps really installed in /Applications first."""

    def test_reads_the_version_and_survives_a_broken_plist(self):
        spec = importlib.util.spec_from_file_location("inventory", SCANNER)
        scanner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(scanner)
        good = plistlib.dumps({"CFBundleShortVersionString": "2.4.4"})
        cases = {"good": (good, "2.4.4"), "list": (plistlib.dumps([1]), ""), "empty": (b"", ""),
                 "text": (b"not a plist", ""), "cut": (good[:-20], ""), "missing": (None, "")}
        for name, (content, expected) in cases.items():
            with self.subTest(name), tempfile.TemporaryDirectory() as tmp:
                app = Path(tmp) / "X.app"
                (app / "Contents").mkdir(parents=True)
                if content is not None:
                    (app / "Contents" / "Info.plist").write_bytes(content)
                self.assertEqual(expected, scanner.app_version(app))


if __name__ == "__main__":
    unittest.main()
