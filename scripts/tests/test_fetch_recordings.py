"""Tests of scripts/fetch-recordings.py with a local git repo in place of tunerr-private."""

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
FOREST = b"forest clip"
RAIN = b"rain clip"
MANIFEST_JSON = b'{"clips": []}\n'


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def entry(path, data):
    return {"path": path, "size": len(data), "sha256": sha256(data)}


class Setup:
    """A private origin repo with two commits, and a public repo whose manifest pins the first one."""

    def __init__(self, temp: Path):
        self.temp = temp
        self.env = {
            **os.environ, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "HOME": str(temp / "home")}
        self.env.pop("TUNERR_PRIVATE_DIR", None)
        self.origin = temp / "private-origin"
        self.origin.mkdir()
        self.git(self.origin, "init", "-q", "-b", "main")
        self.files = {"Audio/forest/1.mp3": FOREST, "Audio/forest/manifest.json": MANIFEST_JSON, "Audio/rain/2.mp3": RAIN}
        for path, data in self.files.items():
            self.write(self.origin / path, data)
        self.write(self.origin / "notes/readme.md", b"notes\n")
        self.first = self.commit(self.origin, "First")
        self.write(self.origin / "Audio/rain/2.mp3", b"a newer rain clip")
        self.second = self.commit(self.origin, "Second")

        self.public = temp / "public"
        self.public.mkdir()
        self.git(self.public, "init", "-q", "-b", "main")
        (self.public / "scripts").mkdir()
        for name in ("fetch-recordings.py", "recorded_scenes.py"):
            shutil.copy2(SCRIPTS / name, self.public / "scripts")
        for scene, kind in (("forest", "nature"), ("rain", "nature"), ("lofi", "music")):
            self.write(self.public / f"Resources/Scenes/{scene}.json", f'{{"id": "{scene}", "kind": "{kind}"}}'.encode())
        self.write_manifest(self.first, self.files)
        self.write(self.public / ".gitignore", b"/.private/\n/Resources/Audio/forest/\n/Resources/Audio/rain/\n")
        self.commit(self.public, "Public")

    def git(self, cwd, *args):
        result = subprocess.run(["git", *args], cwd=cwd, env=self.env, capture_output=True, text=True, check=True)
        return result.stdout.strip()

    def commit(self, cwd, message):
        self.git(cwd, "add", "-A")
        self.git(cwd, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "-m", message)
        return self.git(cwd, "rev-parse", "HEAD")

    @staticmethod
    def write(path, data):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def write_manifest(self, commit, files, checkout=None):
        manifest = {
            "repo": str(self.origin), "commit": commit, "files": [entry(path, data) for path, data in files.items()]}
        ((checkout or self.public) / "scripts/recordings.json").write_text(json.dumps(manifest))

    def run(self, *args, checkout=None, env=None):
        checkout = checkout or self.public
        return subprocess.run(
            ["python3", "-I", str(checkout / "scripts/fetch-recordings.py"), *args], cwd=checkout,
            env={**self.env, **(env or {})}, capture_output=True, text=True)

    def audio(self, checkout=None):
        folder = (checkout or self.public) / "Resources"
        return {
            path.relative_to(folder).as_posix(): path.read_bytes()
            for path in (folder / "Audio").rglob("*") if path.is_file()}

    def stub_git(self, stderr="", code=0):
        """A git on PATH that logs each call with its prompt settings, and fails clone and fetch when `code` is set."""
        folder = self.temp / "stub"
        folder.mkdir(exist_ok=True)
        log = self.temp / "git.log"
        stub = folder / "git"
        stub.write_text(
            "#!/bin/sh\n"
            f'echo "$* prompt=$GIT_TERMINAL_PROMPT askpass=[$GIT_ASKPASS] ssh=[$GIT_SSH_COMMAND] gcm=$GCM_INTERACTIVE" >> "{log}"\n'
            f'case "$*" in *clone*|*fetch*) if [ {code} -ne 0 ]; then echo "{stderr}" >&2; exit {code}; fi;; esac\n'
            f'exec "{shutil.which("git")}" "$@"\n')
        stub.chmod(0o755)
        return {"PATH": f"{folder}:{self.env['PATH']}"}, log


class FetchRecordingsTests(unittest.TestCase):
    def setUp(self):
        temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, temp)
        self.setup = Setup(temp)

    def assertRun(self, result, code=0):
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_first_fetch_copies_every_file_and_a_second_run_copies_none(self):
        output = self.assertRun(self.setup.run())
        self.assertIn("copied Audio/forest/1.mp3", output)
        self.assertEqual(self.setup.audio(), self.setup.files)
        self.assertTrue((self.setup.public / ".private/.git").exists())
        output = self.assertRun(self.setup.run())
        self.assertIn("All recordings agree with the manifest", output)
        self.assertNotIn("copied", output)

    def test_fetch_takes_the_pinned_commit_and_leaves_the_private_working_tree_unchanged(self):
        private = self.setup.public / ".private"
        self.setup.git(self.setup.temp, "clone", "-q", str(self.setup.origin), str(private))
        (private / "Audio/forest/1.mp3").write_bytes(b"an edit in the private working tree")
        status = self.setup.git(private, "status", "--porcelain")
        self.assertRun(self.setup.run())
        self.assertEqual(self.setup.audio(), self.setup.files)
        self.assertEqual(self.setup.git(private, "rev-parse", "HEAD"), self.setup.second)
        self.assertEqual(self.setup.git(private, "status", "--porcelain"), status)
        self.assertEqual((private / "Audio/forest/1.mp3").read_bytes(), b"an edit in the private working tree")

    def test_fetch_gets_a_pinned_commit_that_the_checkout_lacks(self):
        private = self.setup.public / ".private"
        self.setup.git(self.setup.temp, "clone", "-q", str(self.setup.origin), str(private))
        self.setup.git(private, "reset", "-q", "--hard", self.setup.first)
        self.setup.git(private, "update-ref", "-d", "refs/remotes/origin/main")
        self.setup.git(private, "reflog", "expire", "--expire=now", "--all")
        self.setup.git(private, "gc", "-q", "--prune=now")
        newer = {**self.setup.files, "Audio/rain/2.mp3": b"a newer rain clip"}
        self.setup.write_manifest(self.setup.second, newer)
        self.assertRun(self.setup.run())
        self.assertEqual(self.setup.audio(), newer)

    def test_fetch_in_a_linked_worktree_reads_the_main_checkouts_private_checkout(self):
        self.assertRun(self.setup.run())
        worktree = self.setup.temp / "worktree"
        self.setup.git(self.setup.public, "worktree", "add", "-q", str(worktree))
        stub, log = self.setup.stub_git()
        self.assertRun(self.setup.run(checkout=worktree, env=stub))
        self.assertEqual(self.setup.audio(worktree), self.setup.files)
        self.assertFalse((worktree / ".private").exists())
        self.assertNotIn("clone", log.read_text())

    def test_private_dir_from_the_environment(self):
        private = self.setup.temp / "elsewhere"
        self.assertRun(self.setup.run(env={"TUNERR_PRIVATE_DIR": str(private)}))
        self.assertTrue((private / ".git").exists())
        self.assertFalse((self.setup.public / ".private").exists())

    def test_fetch_replaces_a_short_file_and_removes_an_extra_file(self):
        self.assertRun(self.setup.run())
        audio = self.setup.public / "Resources/Audio"
        (audio / "forest/1.mp3").write_bytes(FOREST[:3])
        (audio / "rain/extra.mp3").write_bytes(b"extra")
        output = self.assertRun(self.setup.run())
        self.assertIn("replaced Audio/forest/1.mp3", output)
        self.assertIn("removed Audio/rain/extra.mp3", output)
        self.assertEqual(self.setup.audio(), self.setup.files)

    def test_no_access_exits_with_3_and_never_prompts(self):
        messages = [
            "remote: Repository not found.",
            "fatal: could not read Username for 'https://github.com': terminal prompts disabled",
        ]
        for message in messages:
            with self.subTest(message):
                stub, log = self.setup.stub_git(stderr=message, code=128)
                output = self.assertRun(self.setup.run(env=stub), code=3)
                self.assertIn("private", output)
                self.assertIn("hidden", output)
                self.assertEqual(self.setup.audio(), {})
                self.assertIn("prompt=0 askpass=[] ssh=[ssh -o BatchMode=yes] gcm=never", log.read_text())

    def test_another_clone_failure_exits_with_1(self):
        stub, _ = self.setup.stub_git(stderr="fatal: unable to access: Could not resolve host", code=128)
        self.assertRun(self.setup.run(env=stub), code=1)

    def test_check_mode_uses_no_network_and_changes_nothing(self):
        stub, log = self.setup.stub_git(stderr="no network in check mode", code=128)
        for path, data in self.setup.files.items():
            self.setup.write(self.setup.public / "Resources" / path, data)
        output = self.assertRun(self.setup.run("--check", env=stub))
        self.assertIn("All recordings agree with the manifest", output)
        (self.setup.public / "Resources/Audio/forest/1.mp3").unlink()
        (self.setup.public / "Resources/Audio/rain/extra.mp3").write_bytes(b"extra")
        output = self.assertRun(self.setup.run("--check", env=stub), code=1)
        self.assertIn("Audio/forest/1.mp3", output)
        self.assertIn("Audio/rain/extra.mp3", output)
        self.assertIn("fetch-recordings.py", output)
        self.assertFalse((self.setup.public / ".private").exists())
        self.assertFalse((self.setup.public / "Resources/Audio/forest/1.mp3").exists())
        calls = log.read_text() if log.exists() else ""
        self.assertNotIn("clone", calls)
        self.assertNotIn("fetch", calls)

    def test_fetch_stops_when_the_manifest_pins_no_commit(self):
        self.setup.write_manifest("", self.setup.files)
        output = self.assertRun(self.setup.run(), code=1)
        self.assertIn("commit", output)

    def test_fetch_stops_when_the_pinned_commit_disagrees_with_the_manifest(self):
        self.setup.write_manifest(self.setup.second, self.setup.files)
        output = self.assertRun(self.setup.run(), code=1)
        self.assertIn("Audio/rain/2.mp3", output)

    def test_update_manifest_pins_the_checkout_head(self):
        self.assertRun(self.setup.run())
        private = self.setup.public / ".private"
        self.assertRun(self.setup.run("--update-manifest"))
        manifest = json.loads((self.setup.public / "scripts/recordings.json").read_text())
        self.assertEqual(manifest["commit"], self.setup.second)
        self.assertEqual(manifest["repo"], str(self.setup.origin))
        self.assertIn(entry("Audio/rain/2.mp3", b"a newer rain clip"), manifest["files"])
        self.assertEqual(len(manifest["files"]), 3)
        (private / "Audio/rain/2.mp3").write_bytes(b"uncommitted")
        output = self.assertRun(self.setup.run("--update-manifest"), code=1)
        self.assertIn("uncommitted", output)


    def test_a_manifest_path_outside_a_recorded_folder_stops_the_fetch(self):
        for path in ("Audio/lofi/bass.caf", "Audio/forest/../../../x", "Audio/forest/sub/x.mp3", "Scenes/forest.json"):
            with self.subTest(path):
                self.setup.write_manifest(self.setup.first, {**self.setup.files, path: b"x"})
                for args in ((), ("--check",)):
                    output = self.assertRun(self.setup.run(*args), code=1)
                    self.assertIn(path, output)
                self.assertEqual(self.setup.audio(), {})

    def test_extra_files_stay_when_the_fetch_fails(self):
        extra = self.setup.public / "Resources/Audio/rain/extra.mp3"
        self.setup.write(extra, b"extra")
        stub, _ = self.setup.stub_git(stderr="remote: Repository not found.", code=128)
        self.assertRun(self.setup.run(env=stub), code=3)
        self.assertTrue(extra.exists())

    def test_a_tree_without_git_gets_a_clear_message(self):
        plain = self.setup.temp / "plain"
        shutil.copytree(self.setup.public, plain, ignore=shutil.ignore_patterns(".git"))
        output = self.assertRun(self.setup.run(checkout=plain), code=1)
        self.assertIn("TUNERR_PRIVATE_DIR", output)
        self.assertNotIn("Traceback", output)


if __name__ == "__main__":
    unittest.main()
