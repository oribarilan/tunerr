"""Tests of scripts/make-public-tree.sh, with a throwaway bare repo in place of the public repo and a stub scan."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
REPO = SCRIPTS.parent
LOCAL_FILES = ["Config/Signing.local.xcconfig", "Config/private-patterns.local"]
# The stub scan logs its arguments and stdin to the file in SCAN_LOG, and exits with SCAN_EXIT.
SCAN_STUB = """#!/bin/sh
{ echo "args: $*"; cat; } >> "$SCAN_LOG"
exit "${SCAN_EXIT:-0}"
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


class MakePublicTreeTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.temp = Path(folder.name)
        self.log = self.temp / "scan.log"
        self.env = {
            **os.environ, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "HOME": str(self.temp),
            "SCAN_LOG": str(self.log)}
        self.public = self.temp / "public.git"
        seed = self.temp / "seed"
        write(seed / "README.md", "# tunerr\n")
        self.git(seed, "init", "-q", "-b", "main")
        self.git(seed, "add", "-A")
        self.git(seed, "-c", "user.name=GitHub", "-c", "user.email=noreply@github.com", "commit", "-q", "-m",
                 "Initial commit")
        self.git(self.temp, "clone", "-q", "--bare", str(seed), str(self.public))
        self.env["TUNERR_PUBLIC_URL"] = str(self.public)

        self.old = self.temp / "old"
        tracked = {
            ".gitignore": (REPO / ".gitignore").read_text(),
            ".githooks/pre-push": "#!/bin/sh\n",
            "README.md": "# Tunerr\n",
            "Core/Sources/App.swift": "let app = 1\n",
            "scripts/check-public.sh": SCAN_STUB,
            "scripts/make-public-tree.sh": (SCRIPTS / "make-public-tree.sh").read_text(),
            "scripts/public-paths.txt": "# allowed\nCore/\nscripts/\nReleaseNotes/\nprototypes/music/\n"
                                        "prototypes/techno/\n.githooks/\n.gitignore\nREADME.md\n",
            "research/notes.md": "private\n",
            "backlog.md": "private\n",
        }
        for path, text in tracked.items():
            write(self.old / path, text)
        for script in ("scripts/check-public.sh", "scripts/make-public-tree.sh"):
            (self.old / script).chmod(0o755)
        self.git(self.old, "init", "-q", "-b", "v1")
        self.git(self.old, "config", "user.name", "Owner")
        self.git(self.old, "config", "user.email", "owner@example.com")
        self.git(self.old, "add", "-A")
        self.git(self.old, "commit", "-q", "-m", "Start")
        self.sha = self.git(self.old, "rev-parse", "HEAD").strip()
        untracked = {
            "prototypes/music/lofi.html": "lofi\n",
            "prototypes/techno/techno.html": "techno\n",
            "prototypes/scenes/forest/scene.json": "{}\n",
            "Config/Signing.local.xcconfig": "DEVELOPMENT_TEAM = TEAM123456\n",
            "Config/private-patterns.local": "a private string\n",
        }
        for path, text in untracked.items():
            write(self.old / path, text)
        self.cut = self.temp / "cut"

    def git(self, cwd, *args):
        return subprocess.run(
            ["git", *args], cwd=cwd, env=self.env, capture_output=True, text=True, check=True).stdout

    def make(self, *flags, env=None):
        return subprocess.run(
            ["bash", "scripts/make-public-tree.sh", *flags, self.sha, str(self.cut)],
            cwd=self.old, env={**self.env, **(env or {})}, stdin=subprocess.DEVNULL, capture_output=True, text=True)

    def test_the_cut_is_one_commit_with_only_allowed_paths(self):
        result = self.make()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git(self.cut, "rev-list", "--count", "origin/main..main").strip(), "1")
        self.assertEqual(self.git(self.cut, "log", "-1", "--format=%an <%ae>").strip(), "Owner <owner@example.com>")
        self.assertEqual(sorted(self.git(self.cut, "ls-files").split()), [
            ".githooks/pre-push", ".gitignore", "Core/Sources/App.swift", "README.md", "prototypes/music/lofi.html",
            "prototypes/techno/techno.html", "scripts/check-public.sh", "scripts/make-public-tree.sh",
            "scripts/public-paths.txt"])
        self.assertEqual((self.cut / "README.md").read_text(), "# Tunerr\n")

    def test_the_hooks_path_is_set_and_the_local_files_are_ignored(self):
        self.assertEqual(self.make().returncode, 0)
        self.assertEqual(self.git(self.cut, "config", "core.hooksPath").strip(), ".githooks")
        for path in LOCAL_FILES:
            self.assertEqual((self.cut / path).read_text(), (self.old / path).read_text())
        self.assertEqual(self.git(self.cut, "status", "--porcelain", "--untracked-files=all"), "")

    def test_the_scan_checks_the_new_commit(self):
        self.assertEqual(self.make().returncode, 0)
        self.assertEqual(self.log.read_text(), "args: --commits origin/main..main\n")

    def test_a_failed_scan_fails_the_script(self):
        self.assertNotEqual(self.make(env={"SCAN_EXIT": "1"}).returncode, 0)

    def test_a_missing_local_file_stops_before_the_clone(self):
        for path in LOCAL_FILES:
            with self.subTest(path):
                hidden = self.temp / "hidden"
                (self.old / path).rename(hidden)
                result = self.make()
                hidden.rename(self.old / path)
                self.assertEqual(result.returncode, 1)
                self.assertIn(path, result.stderr)
                self.assertFalse(self.cut.exists())

    def test_a_dry_run_skips_the_local_files_and_scans_as_a_push_to_a_fork(self):
        for path in LOCAL_FILES:
            (self.old / path).unlink()
        result = self.make("--skip-local-checks")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("dry run", result.stderr)
        self.assertFalse((self.cut / "Config").exists())
        tip, base = (self.git(self.cut, "rev-parse", ref).strip() for ref in ("main", "origin/main"))
        self.assertEqual(self.log.read_text(), (
            "args: --push origin dry run without the local checks\n"
            f"refs/heads/main {tip} refs/heads/main {base}\n"))

    def test_an_existing_folder_stops_the_script(self):
        self.cut.mkdir()
        result = self.make()
        self.assertEqual(result.returncode, 1)
        self.assertIn("exists already", result.stderr)

    def test_the_old_repo_does_not_change(self):
        before = [self.git(self.old, *args) for args in (("remote",), ("branch", "-a"), ("status", "--porcelain"))]
        self.assertEqual(self.make().returncode, 0)
        after = [self.git(self.old, *args) for args in (("remote",), ("branch", "-a"), ("status", "--porcelain"))]
        self.assertEqual(after, before)
        self.assertEqual(before[0], "")


if __name__ == "__main__":
    unittest.main()
