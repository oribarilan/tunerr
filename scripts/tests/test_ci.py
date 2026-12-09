"""Tests of the CI scripts: ci-public-scan.sh, ci-rule-files.sh, ci-build-test.sh and check-swift.sh."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_check_public import LOGIN, SCRIPTS, ScanRepo

STRANGER = "someone"
OWNER = "the-owner"
ENV = {**os.environ, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"}


def stub(folder, name, text):
    path = folder / name
    path.write_text(text)
    path.chmod(0o755)


def logging_stub(folder, name, log, exit_code=0):
    stub(folder, name, f'#!/bin/sh\necho "{name} $*" >> "{log}"\nexit {exit_code}\n')


class PublicScanJobTests(unittest.TestCase):
    """scripts/ci-public-scan.sh on throwaway repos, with the event in the environment as the workflow sets it."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.repo = ScanRepo(Path(folder.name) / "repo")
        self.repo.env["PATH"] += ":/usr/bin"
        for name in ("ci-public-scan.sh", "ci-rule-files.sh"):
            shutil.copy2(SCRIPTS / name, self.repo.root / "scripts")

    def job(self, event="pull_request", author=STRANGER, base=None, base_ref="main", default_branch="main"):
        env = {
            **self.repo.env, "EVENT": event, "HEAD": self.repo.git("rev-parse", "HEAD"), "BASE_REF": base_ref,
            "BASE": self.repo.base if base is None else base, "DEFAULT_BRANCH": default_branch, "AUTHOR": author,
            "OWNER": OWNER}
        return subprocess.run(
            ["bash", "scripts/ci-public-scan.sh"], cwd=self.repo.root, env=env, capture_output=True, text=True)

    def change(self, path):
        file = self.repo.root / path
        text = file.read_text() if file.exists() else ""
        self.repo.commit({path: text + "# one more line\n"})

    def test_a_clean_pull_request_passes(self):
        self.repo.commit({"Core/b.swift": "let b = 2\n"})
        result = self.job()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("::", result.stdout)

    def test_a_home_folder_path_in_the_range_fails(self):
        self.repo.commit({"Core/b.swift": f"// /Users/{LOGIN}/notes.txt\n"})
        result = self.job()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("Core/b.swift", result.stdout + result.stderr)

    def test_a_strangers_change_to_a_flagged_file_fails(self):
        for path in ("scripts/public-paths.txt", "scripts/check-public.py", ".github/workflows/ci.yml",
                     ".githooks/pre-push", "scripts/ci-public-scan.sh", "scripts/check-swift.sh"):
            with self.subTest(path=path):
                self.change(path)
                result = self.job()
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn("::error::", result.stdout)
                self.assertIn(path, result.stdout)

    def test_the_owners_change_to_a_flagged_file_only_warns(self):
        self.change("scripts/public-paths.txt")
        for event in ("pull_request", "push"):
            with self.subTest(event=event):
                result = self.job(event=event, author=OWNER)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("::warning::", result.stdout)

    def test_a_push_by_another_actor_only_warns(self):
        self.change("scripts/public-paths.txt")
        result = self.job(event="push", author=STRANGER)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("::warning::", result.stdout)

    def test_a_pull_request_scans_from_its_merge_base_not_the_whole_history(self):
        self.repo.commit({"Core/b.swift": "let b = 2\n"})
        result = self.job(base="")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(f"{self.repo.base}..", self.repo.gitleaks_log.read_text())
        self.assertNotIn("--all", self.repo.gitleaks_log.read_text())

    def test_a_pull_request_without_a_merge_base_fails(self):
        self.repo.commit({"Core/b.swift": "let b = 2\n"})
        result = self.job(base_ref="missing")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("No merge base", result.stdout)
        self.assertFalse(self.repo.gitleaks_log.exists())

    def test_a_push_with_an_empty_or_zero_before_commit_scans_from_the_merge_base(self):
        self.change("scripts/public-paths.txt")
        for base in ("", "0" * 40):
            with self.subTest(base=base):
                result = self.job(event="push", author=OWNER, base=base)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("merge base with origin/main", result.stdout)
                self.assertIn("::warning::", result.stdout)
                self.assertNotIn("--all", self.repo.gitleaks_log.read_text())

    def test_a_push_without_a_merge_base_scans_the_whole_history_and_still_flags(self):
        self.change("scripts/public-paths.txt")
        result = self.job(event="push", author=OWNER, base="", default_branch="missing")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("whole history", result.stdout)
        self.assertIn("--all", self.repo.gitleaks_log.read_text())
        self.assertIn("scripts/public-paths.txt", result.stdout)

    def test_a_push_that_renames_a_flagged_file_names_its_old_path(self):
        renamed_from = self.repo.commit({".githooks/old-hook": "#!/bin/sh\necho a hook with some text\n"})
        self.repo.git("mv", ".githooks/old-hook", "Core/hook.txt")
        self.repo.commit({})
        result = self.job(event="push", author=OWNER, base=renamed_from)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("::warning::", result.stdout)
        self.assertIn(".githooks/old-hook", result.stdout)

    def test_scheduled_and_manual_runs_scan_the_whole_history(self):
        for event in ("schedule", "workflow_dispatch"):
            with self.subTest(event=event):
                result = self.job(event=event, base="", base_ref="")
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("--all", self.repo.gitleaks_log.read_text())
                self.repo.gitleaks_log.unlink()


class RuleFilesTests(unittest.TestCase):
    """scripts/ci-rule-files.sh, which the rule guard runs from the base branch with the names from the GitHub API."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.stubs = self.folder / "bin"
        self.stubs.mkdir()
        self.log = self.folder / "gh.log"

    def run_script(self, *args, names="", author=STRANGER, changed_files=None):
        env = {**ENV, "PATH": f"{self.stubs}:{os.environ['PATH']}", "AUTHOR": author, "OWNER": OWNER}
        if changed_files is not None:
            env["CHANGED_FILES"] = str(changed_files)
        return subprocess.run(
            ["bash", str(SCRIPTS / "ci-rule-files.sh"), *args], env=env, input=names, capture_output=True, text=True)

    def gh_stub(self, rows, exit_code=0):
        """A gh that logs its arguments and prints one "<filename>\\t<previous filename>" row for each file."""
        (self.folder / "rows.txt").write_text("".join(f"{name}\t{old}\n" for name, old in rows))
        stub(self.stubs, "gh", f'#!/bin/sh\necho "$@" >> "{self.log}"\ncat "{self.folder / "rows.txt"}"\nexit {exit_code}\n')

    def test_names_off_the_list_pass(self):
        result = self.run_script(names="Core/a.swift\nREADME.md\nscripts/credits.py\n")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(result.stdout, "")

    def test_a_pull_request_with_a_flagged_name_fails_for_a_stranger_and_warns_for_the_owner(self):
        self.gh_stub([("Core/a.swift", ""), (".github/workflows/rule-guard.yml", "")])
        result = self.run_script("--pull", "someone/tunerr", "7", changed_files=2)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("::error::", result.stdout)
        self.assertIn(".github/workflows/rule-guard.yml", result.stdout)
        self.assertIn("api repos/someone/tunerr/pulls/7/files --paginate", self.log.read_text())
        result = self.run_script("--pull", "someone/tunerr", "7", author=OWNER, changed_files=2)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("::warning::", result.stdout)

    def test_a_clean_pull_request_passes(self):
        self.gh_stub([("Core/a.swift", ""), ("README.md", "")])
        result = self.run_script("--pull", "someone/tunerr", "7", changed_files=2)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(result.stdout, "")

    def test_the_old_name_of_a_renamed_file_counts(self):
        self.gh_stub([("scripts/renamed.sh", "scripts/ci-build-test.sh")])
        result = self.run_script("--pull", "someone/tunerr", "7", changed_files=1)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("scripts/ci-build-test.sh", result.stdout)

    def test_a_file_count_that_differs_from_the_api_fails(self):
        self.gh_stub([("Core/a.swift", "")])
        result = self.run_script("--pull", "someone/tunerr", "7", author=OWNER, changed_files=2)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("returned 1 files, but the pull request changes 2", result.stdout)

    def test_more_than_3000_files_fail(self):
        self.gh_stub([("Core/a.swift", "")])
        result = self.run_script("--pull", "someone/tunerr", "7", author=OWNER, changed_files=3001)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("at most 3000", result.stdout)

    def test_a_missing_file_count_fails(self):
        self.gh_stub([("Core/a.swift", "")])
        result = self.run_script("--pull", "someone/tunerr", "7", author=OWNER)
        self.assertNotEqual(result.returncode, 0)

    def test_a_failing_api_call_fails_the_check(self):
        self.gh_stub([], exit_code=1)
        result = self.run_script("--pull", "someone/tunerr", "7", changed_files=0)
        self.assertNotEqual(result.returncode, 0)


class BuildTestJobTests(unittest.TestCase):
    """scripts/ci-build-test.sh and scripts/check-swift.sh in a throwaway repo, with stubs for every tool."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        folder = Path(folder.name)
        self.repo = folder / "repo"
        (self.repo / "scripts").mkdir(parents=True)
        (self.repo / "Core/Sources").mkdir(parents=True)
        (self.repo / "Core/Sources/a.swift").write_text("let a = 1\n")
        for name in ("ci-build-test.sh", "check-swift.sh"):
            shutil.copy2(SCRIPTS / name, self.repo / "scripts")
        # A stand-in for the release script tests. It fails when STAND_IN_FAILS is set, to show that the job runs it.
        (self.repo / "scripts/tests").mkdir()
        (self.repo / "scripts/tests/test_release_mac.py").write_text(
            "import os\nimport unittest\n\n\nclass T(unittest.TestCase):\n    def test_stand_in(self):\n"
            "        self.assertNotIn('STAND_IN_FAILS', os.environ)\n")
        subprocess.run(["git", "init", "-q"], cwd=self.repo, env=ENV, check=True)
        subprocess.run(["git", "add", "-A"], cwd=self.repo, env=ENV, check=True)
        self.stubs = folder / "bin"
        self.stubs.mkdir()
        self.calls = folder / "calls.log"
        for tool in ("xcrun", "swift", "xcodebuild", "xcodegen"):
            logging_stub(self.stubs, tool, self.calls)
        self.summary = folder / "summary.md"

    def run_job(self, macos, **extra_env):
        stub(self.stubs, "sw_vers", f"#!/bin/sh\necho {macos}\n")
        env = {**ENV, "PATH": f"{self.stubs}:{os.environ['PATH']}", "GITHUB_STEP_SUMMARY": str(self.summary),
               **extra_env}
        return subprocess.run(
            ["bash", "scripts/ci-build-test.sh"], cwd=self.repo, env=env, capture_output=True, text=True)

    def tools_called(self):
        return [line.split()[0] for line in self.calls.read_text().splitlines()] if self.calls.exists() else []

    def test_an_older_macos_runs_only_the_lint_and_writes_the_skipped_steps(self):
        result = self.run_job("26.0")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.tools_called(), ["xcrun"])
        self.assertIn("swift-format lint --strict", self.calls.read_text())
        self.assertIn("macOS 26.0", self.summary.read_text())
        self.assertIn("Skipped: swift test, the iPhone build, the Mac build", self.summary.read_text())

    def test_failing_release_script_tests_fail_the_job_on_any_macos(self):
        for macos in ("26.0", "27.1"):
            with self.subTest(macos=macos):
                result = self.run_job(macos, STAND_IN_FAILS="1")
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_macos_27_runs_the_tests_and_the_three_builds(self):
        result = self.run_job("27.1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.tools_called(), ["xcrun", "swift", "xcodegen", "xcodebuild", "xcodebuild", "xcodebuild"])
        self.assertIn("swift test --skip tenMinutes", self.calls.read_text())
        self.assertIn("TUNERR_UPDATES", self.calls.read_text().splitlines()[-1])
        self.assertIn("every step on macOS 27.1", self.summary.read_text())

    def test_a_swift_file_over_700_lines_fails_before_any_build(self):
        (self.repo / "Core/Sources/long.swift").write_text("let x = 1\n" * 701)
        subprocess.run(["git", "add", "-A"], cwd=self.repo, env=ENV, check=True)
        result = self.run_job("27.1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("long.swift", result.stderr)
        self.assertEqual(self.tools_called(), ["xcrun"])

    def test_a_lint_finding_fails_before_any_build(self):
        logging_stub(self.stubs, "xcrun", self.calls, exit_code=1)
        result = self.run_job("27.1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("swift-format found problems", result.stderr)
        self.assertEqual(self.tools_called(), ["xcrun"])


if __name__ == "__main__":
    unittest.main()
