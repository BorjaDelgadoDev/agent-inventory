"""Runs the scanner against a fake home folder. Run: python3 -m unittest discover -s tests"""
import json
import os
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
        self.assertEqual({"url", "inline", "prefixed", "split", "header"}, {m["name"] for m in data["mcp"]})
        self.assertEqual(2, len(data["hooks"]))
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
             ".claude/plugins/known_marketplaces.json", "out/last.json", "out/changes.json")
    SHAPES = (
        [], [1], "text", 5, None,
        {"mcpServers": [1], "hooks": [1], "plugins": [1], "projects": [1], "enabledPlugins": [1],
         "permissions": [1], "env": 5, "extraKnownMarketplaces": [1], "ids": 5},
        {"mcpServers": {"a": {"env": 5, "type": 1}, "b": 1}, "hooks": {"Stop": [1, {"hooks": 5}, {"hooks": [1]}]},
         "plugins": {"p": [1, {"installPath": 5, "installedAt": 5}]}, "projects": {"x": 1},
         "permissions": {"allow": 5, "deny": 5}, "extraKnownMarketplaces": {"m": 1, "n": {"source": 1}},
         "ids": [{}]},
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

if __name__ == "__main__":
    unittest.main()
