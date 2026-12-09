"""Tests of scripts/check-public.sh on throwaway git repos.

Each test copies the scan into a new repo, plants commits and runs the scan there. The personal strings are built at
run time, so this file holds none of them and passes the scan itself.
"""

import hashlib
import json
import os
import pwd
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
LOGIN = pwd.getpwuid(os.getuid()).pw_name
OWNER = "owner@example.com"
TEAM = "TEAMID1234"
PRIVATE = "Secret Street 5"
CLIP = b"recorded clip bytes"
PUBLIC_URL = "https://github.com/oribarilan/tunerr.git"
FORK_URL = "https://github.com/someone/tunerr.git"
GITIGNORE = """\
/Resources/Audio/forest/
/.private/
/Config/*.local*
/research
/showcases
/prototypes/*
!/prototypes/music
!/prototypes/techno
"""


class ScanRepo:
    """A throwaway repo with the scan in scripts/, a remote-tracking main at the base commit, and the local files."""

    def __init__(self, root: Path, local_files=True, gitleaks=True, gitleaks_exit=0):
        self.root = root
        self.bin = root.parent / "bin"
        self.bin.mkdir()
        for tool in ("git", "python3"):
            (self.bin / tool).symlink_to(shutil.which(tool))
        self.gitleaks_log = root.parent / "gitleaks.log"
        if gitleaks:
            stub = self.bin / "gitleaks"
            stub.write_text(f'#!/bin/sh\necho "$@" >> "{self.gitleaks_log}"\nexit {gitleaks_exit}\n')
            stub.chmod(0o755)
        self.env = {
            "PATH": f"{self.bin}:/bin",
            "HOME": str(root.parent / "home"),
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
        }
        root.mkdir()
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Owner")
        self.git("config", "user.email", OWNER)
        (root / "scripts").mkdir()
        for name in ("check-public.sh", "check-public.py", "public-paths.txt", "recorded_scenes.py"):
            shutil.copy2(SCRIPTS / name, root / "scripts" / name)
        for scene, kind in (("forest", "nature"), ("lofi", "music"), ("noise", "noise")):
            self.write(f"Resources/Scenes/{scene}.json", json.dumps({"id": scene, "kind": kind}))
        manifest = {"files": [{"path": "Audio/forest/1.mp3", "size": len(CLIP), "sha256": sha256(CLIP)}]}
        (root / "scripts" / "recordings.json").write_text(json.dumps(manifest))
        (root / ".gitleaks.toml").write_text("")
        if local_files:
            self.write("Config/Signing.local.xcconfig", f"DEVELOPMENT_TEAM = {TEAM}\n")
            self.write("Config/private-patterns.local", f"# one string on each line\n\n{PRIVATE}\n")
        self.base = self.commit({".gitignore": GITIGNORE, "Core/a.swift": "let a = 1\n"}, "Base")
        self.git("update-ref", "refs/remotes/origin/main", self.base)

    def git(self, *args, env=None):
        result = subprocess.run(
            ["git", *args], cwd=self.root, env={**self.env, **(env or {})}, capture_output=True, text=True, check=True)
        return result.stdout.strip()

    def write(self, path, content):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            file.write_bytes(content)
        else:
            file.write_text(content)

    def commit(self, files, message="Change", remove=(), author=None, committer_email=None):
        for path, content in files.items():
            self.write(path, content)
        for path in files:
            self.git("add", "-f", path)
        for path in remove:
            self.git("rm", "-q", path)
        env = {}
        if committer_email:
            env = {"GIT_COMMITTER_EMAIL": committer_email}
        args = ["commit", "-q", "--allow-empty", "-m", message]
        if author:
            args += ["--author", author]
        self.git(*args, env=env)
        return self.git("rev-parse", "HEAD")

    def scan(self, *args, stdin=""):
        return subprocess.run(
            ["sh", "scripts/check-public.sh", *args], cwd=self.root, env=self.env, input=stdin, capture_output=True,
            text=True)

    def push(self, url=PUBLIC_URL, tip=None, ref="refs/heads/main"):
        tip = tip or self.git("rev-parse", "HEAD")
        return self.scan("--push", "origin", url, stdin=f"{ref} {tip} {ref} {self.base}\n")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


class ScanTestCase(unittest.TestCase):
    """Throwaway repos and assertions for the scan tests."""

    def setUp(self):
        self.temp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.temp)

    def repo(self, **options):
        return ScanRepo(self.temp / "repo", **options)

    def assertFinding(self, result, *parts):
        output = result.stdout + result.stderr
        self.assertNotEqual(result.returncode, 0, output)
        line = next((line for line in output.splitlines() if all(part in line for part in parts)), None)
        self.assertIsNotNone(line, f"no line with {parts} in:\n{output}")

    def assertPasses(self, result):
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class CheckPublicTests(ScanTestCase):
    def test_clean_push_passes(self):
        repo = self.repo()
        repo.commit({"Core/b.swift": "let b = 2\n"})
        self.assertPasses(repo.push())

    def test_each_planted_text_finding_names_commit_file_and_line(self):
        planted = {
            "a string from the pattern file": f"x\nThe flat is at {PRIVATE}.\n",
            "the email from git config": f"x\nWrite to {OWNER.upper()}.\n",
            "a home folder path of the login": "x\nOpen " + "/Users/" + LOGIN + "/repos/tunerr.\n",
            "an agent temporary folder path": "x\nSee " + "/private/tmp/claude-" + "501/scratchpad/a.png\n",
            "a /var/folders path": "x\nIt wrote " + "/var/folders/" + "ab/cd/T/x.log\n",
            "a ~ path": "x\nRun it from " + "~/" + "repos/tunerr.\n",
            "the team id": f"x\nDEVELOPMENT_TEAM = {TEAM}\n",
        }
        for name, text in planted.items():
            with self.subTest(name):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo")
                commit = repo.commit({"openspec/notes.md": text})
                self.assertFinding(repo.push(), commit, "openspec/notes.md:2:")

    def test_each_planted_file_finding_names_commit_and_file(self):
        planted = {
            "a .p12 file": ("Core/dev.p12", b"key"),
            "a clip in a recorded folder": ("Resources/Audio/forest/2.mp3", b"other clip"),
            "a renamed clip by its hash": ("Core/Tests/fixture.bin", CLIP),
            "a wav outside the music folders": ("Core/Tests/tone.wav", b"wave"),
            "a file in research": ("research/notes.md", "notes\n"),
            "a path outside the allow list": ("Extra/file.txt", "text\n"),
        }
        for name, (path, content) in planted.items():
            with self.subTest(name):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo")
                commit = repo.commit({path: content})
                self.assertFinding(repo.push(), commit, path)

    def test_music_audio_in_a_music_folder_passes(self):
        repo = self.repo()
        repo.commit({"Resources/Audio/lofi/bass.mp3": b"music"})
        self.assertPasses(repo.push())

    def test_tracked_symbolic_link_fails(self):
        repo = self.repo()
        (repo.root / "Core/link").symlink_to("a.swift")
        repo.git("add", "Core/link")
        commit = repo.commit({})
        self.assertFinding(repo.push(), commit, "Core/link", "symbolic link")

    def test_file_added_and_removed_again_fails_in_the_first_commit(self):
        repo = self.repo()
        added = repo.commit({"Resources/Audio/forest/1.mp3": CLIP}, "Add")
        repo.commit({}, "Remove", remove=["Resources/Audio/forest/1.mp3"])
        self.assertFinding(repo.push(), added, "Resources/Audio/forest/1.mp3")

    def test_ignored_private_files_in_the_working_tree_pass(self):
        repo = self.repo()
        repo.write(".private/notes.md", f"{OWNER}\n")
        repo.write("Resources/Audio/forest/1.mp3", CLIP)
        repo.write("research/plan.md", "/Users/" + LOGIN + "/x\n")
        repo.commit({"Core/b.swift": "let b = 2\n"})
        self.assertPasses(repo.push())

    def test_placeholder_in_angle_brackets_passes(self):
        repo = self.repo()
        repo.commit({"openspec/a.md": "Clone to /Users/<name>/repos, /var/folders/<x>/T and /private/tmp/claude-<n>.\n"})
        self.assertPasses(repo.push())

    def test_flattened_home_folder_path_fails(self):
        repo = self.repo()
        commit = repo.commit({"openspec/a.md": "projects/" + "-Users-" + LOGIN + "-repos-tunerr/memory\n"})
        self.assertFinding(repo.push(), commit, "openspec/a.md:1:")

    def test_strict_scans_stop_without_local_data(self):
        cases = {
            "gitleaks": {"gitleaks": False},
            "Config/Signing.local.xcconfig": {"local_files": False},
        }
        for missing, options in cases.items():
            for args in (("--push",), ("--commits",)):
                with self.subTest(missing=missing, mode=args[0]):
                    repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo", **options)
                    repo.commit({"Core/b.swift": "let b = 2\n"})
                    result = repo.push() if args[0] == "--push" else repo.scan("--commits", "origin/main..main")
                    self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                    self.assertIn(missing, result.stderr)

    def test_strict_scan_stops_without_the_pattern_file(self):
        repo = self.repo()
        (repo.root / "Config/private-patterns.local").unlink()
        repo.commit({"Core/b.swift": "let b = 2\n"})
        result = repo.push()
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("Config/private-patterns.local", result.stderr)

    def test_push_to_another_remote_skips_and_names_the_local_checks(self):
        repo = self.repo(local_files=False, gitleaks=False)
        repo.commit({"Core/b.swift": "let b = 2\n"})
        result = repo.push(FORK_URL)
        self.assertPasses(result)
        for name in ("gitleaks", "Config/Signing.local.xcconfig", "Config/private-patterns.local"):
            self.assertIn(name, result.stdout)
        self.assertIn("skipped", result.stdout)

    def test_push_to_another_remote_still_runs_the_other_checks(self):
        repo = self.repo(local_files=False, gitleaks=False)
        commit = repo.commit({"openspec/a.md": "/Users/" + LOGIN + "/x\n"})
        self.assertFinding(repo.push(FORK_URL), commit, "openspec/a.md:1:")

    def test_gitleaks_finding_fails_the_scan(self):
        repo = self.repo(gitleaks_exit=1)
        repo.commit({"Core/b.swift": "let b = 2\n"})
        self.assertFinding(repo.push(), "gitleaks")
        self.assertIn("--not --remotes=origin", repo.gitleaks_log.read_text())

    def test_allow_entry_exempts_only_its_own_commit_and_path(self):
        repo = self.repo()
        text = "Built in " + "/var/folders/" + "ab/T/x\n"
        allowed = repo.commit({"openspec/a.md": text})
        repo.write("scripts/check-public.allow", f"# <sha> <path>\n{allowed} openspec/a.md\n")
        self.assertPasses(repo.push())
        other_path = repo.commit({"openspec/b.md": text})
        self.assertFinding(repo.push(), other_path, "openspec/b.md:1:")
        repo.commit({}, remove=["openspec/b.md"])
        later = repo.commit({"openspec/a.md": text + text})
        self.assertFinding(repo.push(), later, "openspec/a.md:2:")

    def test_allow_entry_does_not_exempt_the_email(self):
        repo = self.repo()
        allowed = repo.commit({"openspec/a.md": f"{OWNER}\n"})
        repo.write("scripts/check-public.allow", f"{allowed} openspec/a.md\n")
        self.assertFinding(repo.push(), allowed, "openspec/a.md:1:")

    def test_other_author_passes_and_other_committer_warns(self):
        repo = self.repo()
        repo.commit({"Core/b.swift": "let b = 2\n"}, author="Someone <someone@example.org>")
        self.assertPasses(repo.push())
        commit = repo.commit({"Core/c.swift": "let c = 3\n"}, committer_email="wrong@example.org")
        result = repo.push()
        self.assertPasses(result)
        self.assertIn("warning", result.stdout + result.stderr)
        self.assertIn(commit, result.stdout + result.stderr)

    def test_ci_range_finds_a_history_email_in_the_range_only(self):
        repo = self.repo(local_files=False)
        repo.commit({"Core/b.swift": "let b = 2\n"}, author="Someone <someone@example.org>")
        old = repo.commit({"openspec/old.md": "someone@example.org\n"})
        start = repo.git("rev-parse", "HEAD")
        new = repo.commit({"openspec/new.md": "Mail SOMEONE@example.org\n"})
        result = repo.scan("--ci", f"{start}..HEAD")
        self.assertFinding(result, new, "openspec/new.md:1:")
        self.assertNotIn(old, result.stdout + result.stderr)
        self.assertFinding(repo.scan("--ci", "--all"), old, "openspec/old.md:1:")

    def test_ci_ignores_noreply_emails(self):
        repo = self.repo(local_files=False)
        repo.commit({"openspec/a.md": "x\n"}, author="Bot <1+bot@users.noreply.github.com>")
        repo.commit({"openspec/b.md": "Mail 1+bot@users.noreply.github.com\n"})
        self.assertPasses(repo.scan("--ci", "--all"))

    def test_path_checks_one_file(self):
        repo = self.repo()
        repo.write("draft.md", "Clean text.\n")
        self.assertPasses(repo.scan("--path", "draft.md"))
        repo.write("draft.md", "x\n" + "/Users/" + LOGIN + "/x\n")
        self.assertFinding(repo.scan("--path", "draft.md"), "draft.md:2:")

    def test_gitignore_must_ignore_the_private_paths(self):
        repo = self.repo()
        commit = repo.commit({".gitignore": GITIGNORE.replace("/research\n", "")})
        self.assertFinding(repo.push(), commit, ".gitignore", "research")

    def test_the_repos_own_gitignore_passes(self):
        repo = self.repo()
        shutil.rmtree(repo.root / "Resources/Scenes")
        shutil.copytree(SCRIPTS.parent / "Resources/Scenes", repo.root / "Resources/Scenes")
        recorded = ["forest", "rain", "tent", "night", "campfire", "ocean", "cafe", "library", "train"]
        files = [{"path": f"Audio/{scene}/manifest.json", "size": 2, "sha256": sha256(b"{}")} for scene in recorded]
        (repo.root / "scripts/recordings.json").write_text(json.dumps({"files": files}))
        repo.commit({".gitignore": (SCRIPTS.parent / ".gitignore").read_text()})
        self.assertPasses(repo.push())

    def test_gitignore_must_not_ignore_a_public_path(self):
        repo = self.repo()
        commit = repo.commit({".gitignore": GITIGNORE + "/Resources/Audio/lofi/\n"})
        self.assertFinding(repo.push(), commit, ".gitignore", "Resources/Audio/lofi/")


    def test_evil_merge_with_a_home_path_fails(self):
        repo = self.repo()
        repo.git("checkout", "-q", "-b", "side")
        repo.commit({"Core/side.swift": "let s = 1\n"}, "Side")
        repo.git("checkout", "-q", "main")
        repo.commit({"Core/main.swift": "let m = 1\n"}, "Main")
        repo.git("merge", "-q", "--no-ff", "--no-commit", "side")
        merge = repo.commit({"openspec/evil.md": "x\n" + "/Users/" + LOGIN + "/repos/x\n"}, "Merge")
        self.assertFinding(repo.push(), merge, "openspec/evil.md:2:")


class MessageAndEncodingTests(ScanTestCase):
    def test_commit_message_with_personal_paths_fails(self):
        repo = self.repo()
        commit = repo.commit(
            {"Core/b.swift": "let b = 2\n"},
            "Fix it\n\nSee " + "/Users/" + LOGIN + "/repos/x and " + "/private/tmp/claude-" + "501/x.png\n")
        self.assertFinding(repo.push(), commit, "commit message:3:")

    def test_commit_message_with_a_private_string_or_the_team_id_fails(self):
        for text in (PRIVATE, TEAM):
            with self.subTest(text):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo")
                commit = repo.commit({"Core/b.swift": "let b = 2\n"}, f"Change\n\nAbout {text}\n")
                self.assertFinding(repo.push(), commit, "commit message:3:")

    def test_commit_message_with_a_sign_off_email_passes(self):
        repo = self.repo()
        repo.commit({"Core/b.swift": "let b = 2\n"}, f"Change\n\nSigned-off-by: Owner <{OWNER}>\n")
        self.assertPasses(repo.push())

    def test_annotated_tag_message_fails(self):
        repo = self.repo()
        repo.commit({"Core/b.swift": "let b = 2\n"})
        repo.git("tag", "-a", "v1", "-m", "Built in " + "/Users/" + LOGIN + "/repos/x")
        tag = repo.git("rev-parse", "v1")
        self.assertFinding(repo.push(tip=tag, ref="refs/tags/v1"), tag, "tag message:1:")

    def test_binary_blob_with_the_email_and_a_home_path_fails(self):
        repo = self.repo()
        home = "/Users/" + LOGIN + "/repos/x"
        commit = repo.commit({"Core/blob.bin": b"\x00\x01" + OWNER.encode() + b"\x00" + home.encode()})
        result = repo.push()
        self.assertFinding(result, commit, "Core/blob.bin", "email")
        self.assertFinding(result, commit, "Core/blob.bin", "home folder path")

    def test_binary_blob_skips_the_generic_patterns(self):
        repo = self.repo()
        repo.commit({"Core/blob.bin": b"\x00\x01" + ("/var/folders/" + "ab/T").encode()})
        self.assertPasses(repo.push())

    def test_utf16_text_with_a_home_path_and_a_private_string_fails(self):
        repo = self.repo()
        text = '"a" = "' + "/var/folders/" + 'ab/T";\n"b" = "' + PRIVATE + '";\n'
        commit = repo.commit({"iOS/Localizable.strings": text.encode("utf-16")})
        result = repo.push()
        self.assertFinding(result, commit, "iOS/Localizable.strings:1:")
        self.assertFinding(result, commit, "iOS/Localizable.strings:2:")

    def test_public_remote_in_another_case_fails_closed(self):
        for url in ("https://github.com/oribarilan/Tunerr.git", "git@github.com:OriBarilan/tunerr.git"):
            with self.subTest(url):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo", local_files=False)
                repo.commit({"Core/b.swift": "let b = 2\n"})
                self.assertEqual(repo.push(url).returncode, 2)

    def test_personal_path_in_a_file_name_fails(self):
        repo = self.repo()
        name = "openspec/" + "-Users-" + LOGIN + "-repos-tunerr.md"
        commit = repo.commit({name: "x\n"})
        self.assertFinding(repo.push(), commit, name, "file name")

    def test_generic_flattened_home_path_fails_in_ci(self):
        repo = self.repo(local_files=False)
        commit = repo.commit({"openspec/a.md": "projects/" + "-Users-" + "someone-repos-x/memory\n"})
        self.assertFinding(repo.scan("--ci", "--all"), commit, "openspec/a.md:1:")

    def test_tilde_dot_path_fails(self):
        repo = self.repo()
        commit = repo.commit({"openspec/a.md": "Edit " + "~/" + ".config/x\n"})
        self.assertFinding(repo.push(), commit, "openspec/a.md:1:")

    def test_utf16_without_a_byte_order_mark_fails(self):
        home = "/Users/" + LOGIN + "/repos/x"
        planted = {
            "a UTF-16LE file": ("iOS/Strings.txt", f"a {PRIVATE} b".encode("utf-16-le")),
            "UTF-16BE in a binary plist": ("macOS/Settings.plist", b"bplist00\x00\x11" + home.encode("utf-16-be")),
            "UTF-16LE at an odd offset": ("Core/blob.bin", b"\x00\x01\x02" + OWNER.encode("utf-16-le")),
        }
        for name, (path, data) in planted.items():
            with self.subTest(name):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo")
                commit = repo.commit({path: data})
                self.assertFinding(repo.push(), commit, path)

    def test_allow_entry_exempts_the_paths_in_one_commit_message(self):
        repo = self.repo()
        text = "Merge\n\nBuilt in " + "/var/folders/" + "ab/T\n"
        allowed = repo.commit({"Core/b.swift": "let b = 2\n"}, text)
        repo.write("scripts/check-public.allow", f"{allowed} commit-message\n")
        self.assertPasses(repo.push())
        other = repo.commit({"Core/c.swift": "let c = 3\n"}, text)
        self.assertFinding(repo.push(), other, "commit message:3:")

    def test_allow_entry_does_not_exempt_the_team_id_in_a_commit_message(self):
        repo = self.repo()
        allowed = repo.commit({"Core/b.swift": "let b = 2\n"}, f"Merge\n\nTeam {TEAM}\n")
        repo.write("scripts/check-public.allow", f"{allowed} commit-message\n")
        self.assertFinding(repo.push(), allowed, "commit message:3:")


class FileTypeTests(ScanTestCase):
    def test_more_audio_types_fail_outside_the_music_folders(self):
        for name in ("tone.caf", "tone.m4a", "tone.aac", "tone.mp4", "tone.opus"):
            with self.subTest(name):
                repo = ScanRepo(Path(tempfile.mkdtemp(dir=self.temp)) / "repo")
                commit = repo.commit({f"Core/Tests/{name}": b"audio"})
                self.assertFinding(repo.push(), commit, name, "audio")

    def test_caf_in_a_music_folder_passes(self):
        repo = self.repo()
        repo.commit({"Resources/Audio/lofi/bass.caf": b"music", "Resources/Audio/lofi/bass.m4a": b"music"})
        self.assertPasses(repo.push())

    def test_an_archive_fails_unless_the_allow_list_names_it(self):
        repo = self.repo()
        commit = repo.commit({"Core/fixtures.zip": b"PK"})
        self.assertFinding(repo.push(), commit, "Core/fixtures.zip", "archive")
        with open(repo.root / "scripts/public-paths.txt", "a") as paths:
            paths.write("Core/fixtures.zip\n")
        self.assertPasses(repo.push())

    def test_gitignore_that_hides_a_music_file_type_fails(self):
        repo = self.repo()
        commit = repo.commit({".gitignore": GITIGNORE + "*.caf\n"})
        self.assertFinding(repo.push(), commit, ".gitignore", "Resources/Audio/lofi/")

    def test_gitleaks_ignores_inline_allow_comments(self):
        repo = self.repo()
        repo.commit({"Core/b.swift": "let b = 2\n"})
        self.assertPasses(repo.push())
        self.assertIn("--ignore-gitleaks-allow", repo.gitleaks_log.read_text())
        repo.gitleaks_log.unlink()
        self.assertPasses(repo.scan("--ci", "--all"))
        self.assertIn("--ignore-gitleaks-allow", repo.gitleaks_log.read_text())


class RecordedSceneTests(ScanTestCase):
    def test_a_recorded_scene_comes_from_its_kind(self):
        repo = self.repo()
        repo.write("Resources/Scenes/cafe.json", json.dumps({"id": "cafe", "kind": "urban"}))
        result = repo.push()
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("cafe", result.stderr)

    def test_a_manifest_folder_must_be_a_recorded_scene(self):
        repo = self.repo()
        manifest = json.loads((repo.root / "scripts/recordings.json").read_text())
        manifest["files"].append({"path": "Audio/lofi/bass.caf", "size": 1, "sha256": sha256(b"x")})
        (repo.root / "scripts/recordings.json").write_text(json.dumps(manifest))
        result = repo.push()
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("Audio/lofi/bass.caf", result.stderr)


if __name__ == "__main__":
    unittest.main()
