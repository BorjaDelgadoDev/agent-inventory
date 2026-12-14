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


if __name__ == "__main__":
    unittest.main()
