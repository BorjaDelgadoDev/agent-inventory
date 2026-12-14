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


if __name__ == "__main__":
    unittest.main()
