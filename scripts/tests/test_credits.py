"""Tests of scripts/credits.py in a throwaway repo with one recorded scene, one music scene and Noise."""

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
CLIP = b"forest clip"
FOLDER_MANIFEST = b"{}\n"
OLD_CREDITS = "the credits before the run\n"


def entry(path, data):
    return {"path": path, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()}


class CreditsTests(unittest.TestCase):
    def setUp(self):
        self.temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.temp)
        self.env = {**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"}
        self.repo = self.temp / "repo"
        files = {
            "Resources/Scenes/forest.json": json.dumps({"title": "Forest", "kind": "nature"}),
            "Resources/Scenes/lofi.json": json.dumps({"title": "Lo-fi", "kind": "music"}),
            "Resources/Scenes/noise.json": json.dumps({"title": "Noise", "kind": "noise"}),
            "Resources/Audio/forest/1_1.mp3": CLIP,
            "Resources/Audio/forest/manifest.json": FOLDER_MANIFEST,
            "Resources/Audio/lofi/bass.caf": b"music",
            "Resources/Audio/lofi/manifest.json": b"{}\n",
            "scripts/license-versions.json": "{}",
            "scripts/recordings.json": json.dumps({"repo": "", "commit": "", "files": [
                entry("Audio/forest/1_1.mp3", CLIP), entry("Audio/forest/manifest.json", FOLDER_MANIFEST)]}),
            "prototypes/scenes/forest/raw/meta.json": json.dumps([
                {"id": "1", "title": "Birds", "user": "someone", "license": "CC0", "url": "https://freesound.org/s/1/"}]),
            "CREDITS": OLD_CREDITS,
        }
        for path, content in files.items():
            file = self.repo / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(content if isinstance(content, bytes) else content.encode())
        for name in ("credits.py", "fetch-recordings.py", "recorded_scenes.py"):
            shutil.copy2(SCRIPTS / name, self.repo / "scripts" / name)
        self.git(self.repo, "init", "-q", "-b", "main")
        (self.repo / ".gitignore").write_text("/prototypes/*\n")
        self.git(self.repo, "add", "-A")
        self.git(self.repo, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "-m", "Base")

    def git(self, cwd, *args):
        subprocess.run(["git", *args], cwd=cwd, env=self.env, capture_output=True, check=True)

    def run_credits(self, checkout=None):
        checkout = checkout or self.repo
        return subprocess.run(
            ["python3", "-I", str(checkout / "scripts/credits.py")], cwd=checkout, env=self.env, capture_output=True,
            text=True)

    def test_credits_skip_the_music_scenes_and_noise(self):
        result = self.run_credits()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        credits = (self.repo / "CREDITS").read_text()
        self.assertIn("Recording: Birds", credits)
        self.assertNotIn("Lo-fi", credits)
        self.assertEqual(json.loads((self.repo / "Resources/credits.json").read_text())[0]["files"],
                         ["Audio/forest/1_1.mp3"])

    def test_credits_refuse_to_write_when_the_recordings_check_fails(self):
        (self.repo / "Resources/Audio/forest/1_1.mp3").unlink()
        result = self.run_credits()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("fetch-recordings.py --check", result.stderr)
        self.assertEqual((self.repo / "CREDITS").read_text(), OLD_CREDITS)
        self.assertFalse((self.repo / "Resources/credits.json").exists())

    def test_a_missing_source_list_names_the_link_script(self):
        (self.repo / "prototypes/scenes/forest/raw/meta.json").unlink()
        result = self.run_credits()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("scripts/link-private.sh", result.stderr)
        self.assertEqual((self.repo / "CREDITS").read_text(), OLD_CREDITS)

    def test_a_linked_worktree_reads_the_source_lists_of_the_main_checkout(self):
        worktree = self.temp / "worktree"
        self.git(self.repo, "worktree", "add", "-q", str(worktree))
        result = self.run_credits(worktree)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Recording: Birds", (worktree / "CREDITS").read_text())


    def test_a_tree_without_git_gets_a_clear_message(self):
        plain = self.temp / "plain"
        shutil.copytree(self.repo, plain, ignore=shutil.ignore_patterns(".git"))
        result = self.run_credits(plain)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("git checkout", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

    def test_an_audio_folder_without_a_scene_file_gets_a_clear_message(self):
        (self.repo / "Resources/Audio/stray").mkdir()
        result = self.run_credits()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Resources/Scenes/stray.json", result.stderr)
        self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
