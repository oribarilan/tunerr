"""Tests of scripts/link-private.sh and the .private/ reminder of .githooks/pre-push, in throwaway repos."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
REPO = SCRIPTS.parent
ENV = {**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"}
LINKS = {
    "research": ".private/notes/research",
    "showcases": ".private/notes/showcases",
    "prototypes/README.md": "../.private/prototypes/README.md",
    "prototypes/scenes": "../.private/prototypes/scenes",
    "prototypes/forest": "../.private/prototypes/forest",
}


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, env=ENV, capture_output=True, text=True, check=True).stdout


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def make_repo(path, files):
    for name, text in files.items():
        write(path / name, text)
    git(path, "init", "-q", "-b", "main")
    git(path, "add", "-A")
    git(path, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "-m", "Start")


class LinkPrivateTests(unittest.TestCase):
    """A public clone with the repo's .gitignore and link script, and a test checkout of the private repo in .private/."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.clone = self.folder / "clone"
        make_repo(self.clone, {
            ".gitignore": (REPO / ".gitignore").read_text(),
            "scripts/link-private.sh": (SCRIPTS / "link-private.sh").read_text(),
            "prototypes/music/index.html": "music\n",
            "prototypes/techno/index.html": "techno\n",
        })
        make_repo(self.clone / ".private", {
            "notes/research/report.md": "report\n",
            "notes/showcases/compose/README.md": "showcase\n",
            "prototypes/README.md": "prototypes\n",
            "prototypes/scenes/forest/scene.json": "{}\n",
            "prototypes/forest/index.html": "forest\n",
        })

    def link(self, cwd=None):
        return subprocess.run(
            ["bash", "scripts/link-private.sh"], cwd=cwd or self.clone, env=ENV, capture_output=True, text=True)

    def assertLinksWork(self, clone):
        for path, target in LINKS.items():
            self.assertEqual(os.readlink(clone / path), target, path)
        self.assertEqual((clone / "research/report.md").read_text(), "report\n")
        self.assertEqual((clone / "prototypes/scenes/forest/scene.json").read_text(), "{}\n")
        self.assertFalse((clone / "prototypes/music").is_symlink())

    def test_the_links_are_relative_and_work(self):
        result = self.link()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertLinksWork(self.clone)

    def test_a_second_run_changes_nothing(self):
        self.link()
        before = {path: os.lstat(self.clone / path).st_ino for path in LINKS}
        result = self.link()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "All links are in place.")
        self.assertEqual({path: os.lstat(self.clone / path).st_ino for path in LINKS}, before)

    def test_a_real_folder_at_a_link_path_stops_the_script_before_any_link(self):
        write(self.clone / "showcases/mine.md", "mine\n")
        result = self.link()
        self.assertEqual(result.returncode, 1)
        self.assertIn("showcases is a real file or folder", result.stderr)
        self.assertEqual((self.clone / "showcases/mine.md").read_text(), "mine\n")
        self.assertFalse((self.clone / "research").exists())

    def test_the_links_work_after_the_clone_moves(self):
        self.link()
        moved = self.folder / "elsewhere" / "clone"
        moved.parent.mkdir()
        shutil.move(self.clone, moved)
        self.assertLinksWork(moved)

    def test_git_status_stays_clean(self):
        self.link()
        self.assertEqual(git(self.clone, "status", "--porcelain"), "")

    def test_a_linked_worktree_links_the_main_checkout(self):
        worktree = self.folder / "worktree"
        git(self.clone, "worktree", "add", "-q", str(worktree))
        result = self.link(cwd=worktree)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertLinksWork(self.clone)
        self.assertFalse((worktree / "research").exists())

    def test_a_missing_private_checkout_stops_with_the_clone_command(self):
        shutil.rmtree(self.clone / ".private")
        result = self.link()
        self.assertEqual(result.returncode, 1)
        self.assertIn("git clone https://github.com/oribarilan/tunerr-private.git .private", result.stderr)


class PrePushReminderTests(unittest.TestCase):
    """The pre-push hook with stubs for the lint and the scan, so only its .private/ reminder runs for real."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        folder = Path(folder.name)
        self.clone = folder / "clone"
        make_repo(self.clone, {
            ".gitignore": "/.private/\n",
            ".githooks/pre-push": (REPO / ".githooks/pre-push").read_text(),
            "scripts/check-public.sh": "#!/bin/sh\ncat >/dev/null\nexit 0\n",
            "scripts/check-swift.sh": (SCRIPTS / "check-swift.sh").read_text(),
            "Core/Sources/a.swift": "let a = 1\n",
        })
        for script in ("check-public.sh", "check-swift.sh"):
            os.chmod(self.clone / "scripts" / script, 0o755)
        remote = folder / "private.git"
        make_repo(folder / "seed", {"notes/research/report.md": "report\n"})
        git(folder, "clone", "-q", "--bare", str(folder / "seed"), str(remote))
        git(folder, "clone", "-q", str(remote), str(self.clone / ".private"))
        self.private = self.clone / ".private"
        stubs = folder / "bin"
        stubs.mkdir()
        (stubs / "xcrun").write_text("#!/bin/sh\nexit 0\n")
        (stubs / "xcrun").chmod(0o755)
        self.env = {**ENV, "PATH": f"{stubs}:{os.environ['PATH']}"}

    def hook(self):
        return subprocess.run(
            ["sh", ".githooks/pre-push", "origin", "https://example.com/fork.git"], cwd=self.clone, env=self.env,
            input="", capture_output=True, text=True)

    def test_no_reminder_when_the_private_checkout_is_pushed(self):
        result = self.hook()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("reminder", result.stderr)

    def test_an_uncommitted_change_gives_a_reminder_and_the_push_goes_on(self):
        write(self.private / "notes/research/report.md", "changed\n")
        result = self.hook()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("has uncommitted changes", result.stderr)

    def test_an_unpushed_commit_gives_a_reminder_and_the_push_goes_on(self):
        write(self.private / "notes/research/new.md", "new\n")
        git(self.private, "add", "-A")
        git(self.private, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "-m", "New")
        result = self.hook()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("has commits that are not pushed", result.stderr)

    def test_the_reminder_reads_the_private_checkout_even_with_git_dir_set(self):
        self.env["GIT_DIR"] = str(self.clone / ".git")
        result = self.hook()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("reminder", result.stderr)


if __name__ == "__main__":
    unittest.main()
