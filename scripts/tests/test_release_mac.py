"""Tests of scripts/release-mac.sh in a throwaway repo, with logging stubs for every tool that builds, signs or sends.

The stubs log each call to calls.log. notarytool, stapler, git push, gh, curl, hdiutil, spctl and the Developer ID
codesign never reach Apple or GitHub. GIT_ALLOW_PROTOCOL=file also keeps a real git from reaching GitHub. The script uses macOS tools (PlistBuddy,
ditto, BSD sed), so the tests run on macOS only.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
REPO = SCRIPTS.parent
STUB_PUBLIC = "stub-public-ed-key"
FEED_URL = "https://github.com/oribarilan/tunerr/releases/latest/download/appcast.xml"
STATE = "build/release/macos-1.1.0-2"
CORE = "1.0.0"
OUTWARD = ("xcrun notarytool", "xcrun stapler", "git push", "gh release create", "hdiutil", "spctl", "codesign --timestamp")

PROJECT = """\
targets:
  Tunerr:
    settings:
      base:
        MARKETING_VERSION: "1.0.0"
        CURRENT_PROJECT_VERSION: "1"
  TunerrMac:
    settings:
      base:
        MARKETING_VERSION: "1.1.0"
        CURRENT_PROJECT_VERSION: "2"
"""

ENTITLEMENTS = """\
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
<array><string>app.tunerr.Tunerr-spks</string><string>app.tunerr.Tunerr-spki</string></array>
</dict></plist>
"""

# A feed as generate_appcast writes it. FEED_BROKEN=1 leaves out the signatures.
APPCAST = """\
#!/bin/bash
echo "generate_appcast $*" >> "$STUB_LOG"
for folder; do :; done
if [ "${FEED_BROKEN:-0}" = 1 ]; then echo "<sparkle:version>2</sparkle:version>" > "$folder/appcast.xml"; exit 0; fi
cat > "$folder/appcast.xml" <<EOF
<rss><channel><item><sparkle:version>2</sparkle:version>
<sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
<description sparkle:format="markdown"><![CDATA[$(cat "$folder"/*.md)]]></description>
<enclosure url="https://github.com/oribarilan/tunerr/releases/download/macos/1.1.0/Tunerr-1.1.0.dmg"
 sparkle:edSignature="c2lnbmF0dXJl" length="9"/></item></channel></rss>
<!-- sparkle-signatures:
edSignature: c2lnbmF0dXJl
length: 1
-->
EOF
"""


def stub(folder: Path, name: str, body: str):
    path = folder / name
    path.write_text(body if body.startswith("#!") else f'#!/bin/bash\necho "{name} $*" >> "$STUB_LOG"\n{body}\n')
    path.chmod(0o755)


def git(cwd: Path, *args: str) -> str:
    env = {**os.environ, "GIT_AUTHOR_NAME": "test", "GIT_AUTHOR_EMAIL": "test@example.invalid",
           "GIT_COMMITTER_NAME": "test", "GIT_COMMITTER_EMAIL": "test@example.invalid"}
    return subprocess.run(["git", *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()


@unittest.skipUnless(sys.platform == "darwin", "release-mac.sh runs on macOS only")
class ReleaseMacTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.log = self.root / "calls.log"
        self.make_private_repo()
        self.make_repo()
        self.make_stubs()
        self.make_app()

    def make_private_repo(self):
        origin, private = self.root / "private-origin.git", self.root / "private"
        git(self.root, "init", "-q", "--bare", str(origin))
        git(self.root, "clone", "-q", str(origin), str(private))
        (private / "a").write_text("a\n")
        git(private, "add", "a")
        git(private, "commit", "-qm", "one")
        git(private, "push", "-q", "origin", "HEAD:main")
        self.recordings_commit = git(private, "rev-parse", "HEAD")

    def make_repo(self):
        self.repo = repo = self.root / "repo"
        for folder in ("scripts", "Config", "Core/Sources/Common", "ReleaseNotes/macos"):
            (repo / folder).mkdir(parents=True)
        shutil.copy(SCRIPTS / "release-mac.sh", repo / "scripts")
        shutil.copy(SCRIPTS / "release-lib.sh", repo / "scripts")
        shutil.copy(REPO / "Config/release.env", repo / "Config")
        (repo / "Core/Sources/Common/CoreVersion.swift").write_text(
            f'enum CoreVersion {{\n    static let current = "{CORE}"\n}}\n')
        stub(repo / "scripts", "check-swift.sh", 'exit "${CHECK_SWIFT_EXIT:-0}"')
        (repo / "scripts/fetch-recordings.py").write_text("print('All recordings agree with the manifest.')\n")
        (repo / "scripts/recordings.json").write_text(f'{{"commit": "{self.recordings_commit}", "files": []}}\n')
        (repo / "project.yml").write_text(PROJECT)
        (repo / "ReleaseNotes/macos/1.1.0.md").write_text("Tunerr now updates itself.\n")
        (repo / ".gitignore").write_text("build/\n")
        git(self.root, "init", "-q", str(repo))
        git(repo, "add", ".")
        git(repo, "commit", "-qm", "Release Tunerr for Mac 1.1.0")
        git(repo, "config", "core.hooksPath", ".githooks")
        # The push URL differs in case from Config/release.env, as GitHub allows.
        git(repo, "remote", "add", "origin", "https://github.com/oribarilan/tunerr.git")
        git(repo, "remote", "set-url", "--push", "origin", "git@github.com:OriBarilan/Tunerr.git")

    def make_stubs(self):
        self.stubs, self.sparkle = self.root / "stubs", self.root / "sparkle"
        self.stubs.mkdir()
        self.sparkle.mkdir()
        real_git = shutil.which("git")
        stub(self.stubs, "git", f'#!/bin/bash\nif [ "$1" = push ]; then echo "git $*" >> "$STUB_LOG"; exit 0; fi\n'
                                f'exec {real_git} "$@"\n')
        stub(self.stubs, "swift", 'exit "${SWIFT_EXIT:-0}"')
        stub(self.stubs, "xcodegen", "")
        stub(self.stubs, "xcodebuild", """\
while [ $# -gt 0 ]; do case $1 in -archivePath) archive=$2;; -exportPath) export=$2;; esac; shift; done
if [ -n "${export:-}" ]; then mkdir -p "$export" && ditto "$APP_TEMPLATE" "$export/Tunerr.app"
elif [ -n "${archive:-}" ]; then mkdir -p "$archive"; fi""")
        stub(self.stubs, "xcrun", 'case $1 in notarytool) exit "${NOTARY_EXIT:-0}";; stapler) exit "${STAPLER_EXIT:-0}";; esac')
        stub(self.stubs, "otool", 'echo "@rpath/Sparkle.framework/Versions/B/Sparkle"')
        stub(self.stubs, "nm", "echo '_OBJC_CLASS_$_SPUStandardUpdaterController'")
        (self.root / "entitlements.plist").write_text(ENTITLEMENTS)
        stub(self.stubs, "codesign", f"""\
case "$*" in
*--entitlements*) cat "{self.root / 'entitlements.plist'}" ;;
-dv*) echo "CodeDirectory v=20500 size=1 flags=0x10000(runtime) hashes=1+1 location=embedded" >&2 ;;
esac""")
        stub(self.stubs, "hdiutil", 'for out; do :; done; echo dmg > "$out"')
        stub(self.stubs, "spctl", "")
        stub(self.stubs, "gh", 'if [ "$1 $2" = "release view" ]; then echo "release not found" >&2; exit 1; fi')
        stub(self.stubs, "curl", "printf 404")
        stub(self.sparkle, "generate_keys", f'[ "$*" = "--account tunerr -p" ] || exit 9\necho {STUB_PUBLIC}')
        stub(self.sparkle, "generate_appcast", APPCAST)

    def make_app(self):
        self.app = self.root / "Tunerr.app"
        (self.app / "Contents/MacOS").mkdir(parents=True)
        (self.app / "Contents/MacOS/Tunerr").write_text("binary\n")
        plist = self.app / "Contents/Info.plist"
        subprocess.run(["plutil", "-create", "xml1", str(plist)], check=True)
        for key, value in (("CFBundleIdentifier", "app.tunerr.Tunerr"), ("CFBundleVersion", "2"),
                           ("SUPublicEDKey", STUB_PUBLIC), ("SUFeedURL", FEED_URL)):
            subprocess.run(["plutil", "-insert", key, "-string", value, str(plist)], check=True)

    def run_script(self, *args, **env):
        self.log.write_text("")
        full_env = {**os.environ, "PATH": f"{self.stubs}:{os.environ['PATH']}", "STUB_LOG": str(self.log),
                    "TUNERR_SPARKLE_BIN": str(self.sparkle), "TUNERR_PRIVATE_DIR": str(self.root / "private"),
                    "APP_TEMPLATE": str(self.app), "GIT_ALLOW_PROTOCOL": "file", **env}
        result = subprocess.run(["scripts/release-mac.sh", "1.1.0", *args], cwd=self.repo, env=full_env,
                                capture_output=True, text=True)
        return result, result.stdout + result.stderr

    def done(self, step) -> bool:
        return (self.repo / STATE / f"{step}.done").exists()

    def calls(self) -> str:
        return self.log.read_text()

    def assertStopped(self, result, output, step):
        self.assertNotEqual(result.returncode, 0, output)
        self.assertFalse(self.done(step), f"{step}.done was written after a failure:\n{output}")

    def test_without_a_flag_it_builds_and_verifies_then_waits_at_notarize(self):
        result, output = self.run_script()
        self.assertEqual(result.returncode, 0, output)
        self.assertTrue(self.done("build") and self.done("verify"))
        self.assertIn("--approve notarize", output)
        self.assertFalse([c for c in OUTWARD if c in self.calls()], self.calls())
        self.assertEqual((self.repo / STATE / "sha").read_text().strip(), git(self.repo, "rev-parse", "HEAD"))

    def test_a_failing_lint_stops_the_build(self):
        result, output = self.run_script(CHECK_SWIFT_EXIT="1")
        self.assertStopped(result, output, "build")
        self.assertNotIn("xcodebuild", self.calls())

    def test_failing_core_tests_stop_the_build(self):
        result, output = self.run_script(SWIFT_EXIT="1")
        self.assertStopped(result, output, "build")
        self.assertNotIn("xcodebuild", self.calls())

    def test_a_failing_notary_submission_stops_the_notarize_step(self):
        self.run_script()
        result, output = self.run_script("--approve", "notarize", NOTARY_EXIT="1")
        self.assertStopped(result, output, "notarize")
        self.assertNotIn("xcrun stapler", self.calls())

    def test_a_failing_staple_stops_the_notarize_step(self):
        self.run_script()
        result, output = self.run_script("--approve", "notarize", STAPLER_EXIT="1")
        self.assertStopped(result, output, "notarize")
        self.assertNotIn("hdiutil", self.calls())

    def test_the_notarize_flag_opens_only_its_step(self):
        self.run_script()
        result, output = self.run_script("--approve", "notarize")
        self.assertEqual(result.returncode, 0, output)
        self.assertTrue(self.done("notarize") and self.done("feed"))
        self.assertEqual(self.calls().count("xcrun notarytool submit"), 2)
        self.assertIn("--approve tag", output)
        self.assertNotIn("git push", self.calls())

    def test_a_feed_without_signatures_stops_the_feed_step(self):
        self.run_script()
        result, output = self.run_script("--approve", "notarize", FEED_BROKEN="1")
        self.assertStopped(result, output, "feed")
        self.assertIn("sparkle:edSignature", output)

    def test_the_tags_go_on_the_recorded_commit_and_only_they_are_pushed(self):
        self.run_script()
        self.run_script("--approve", "notarize")
        result, output = self.run_script("--approve", "tag")
        self.assertEqual(result.returncode, 0, output)
        self.assertIn(f"git push origin refs/tags/macos/1.1.0 refs/tags/core/{CORE}\n", self.calls())
        sha = (self.repo / STATE / "sha").read_text().strip()
        self.assertEqual(git(self.repo, "rev-parse", "macos/1.1.0^{commit}"), sha)
        self.assertIn("--approve release", output)

    def test_an_origin_that_pushes_elsewhere_is_refused(self):
        self.run_script()
        self.run_script("--approve", "notarize")
        git(self.repo, "remote", "set-url", "--push", "origin", "https://github.com/oribarilan/tunerr-private.git")
        result, output = self.run_script("--approve", "tag")
        self.assertStopped(result, output, "tag")
        self.assertNotIn("git push", self.calls())

    def test_the_feed_and_the_release_use_the_notes_of_the_release_commit(self):
        self.run_script()
        self.run_script("--approve", "notarize")
        self.run_script("--approve", "tag")
        (self.repo / "ReleaseNotes/macos/1.1.0.md").write_text("Edited after the build.\n")
        result, output = self.run_script("--approve", "release")
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("Tunerr now updates itself.", (self.repo / STATE / "feed/appcast.xml").read_text())
        self.assertIn(f"--notes-file {STATE}/notes.md", self.calls())
        self.assertEqual((self.repo / STATE / "notes.md").read_text(), "Tunerr now updates itself.\n")

    def test_a_new_commit_after_the_build_stops_the_script(self):
        self.run_script()
        git(self.repo, "commit", "-q", "--allow-empty", "-m", "later")
        result, output = self.run_script("--approve", "notarize")
        self.assertNotEqual(result.returncode, 0, output)
        self.assertIn("recorded", output)
        self.assertFalse(self.done("notarize"))

    def test_the_printed_reset_keeps_the_app_store_record(self):
        self.run_script()
        (self.repo / STATE / "appstore").mkdir()
        (self.repo / STATE / "appstore/sha").write_text(git(self.repo, "rev-parse", "HEAD") + "\n")
        git(self.repo, "commit", "-q", "--allow-empty", "-m", "later")
        result, output = self.run_script()
        self.assertNotEqual(result.returncode, 0, output)
        command = next(line.strip() for line in output.splitlines() if line.strip().startswith("find "))
        subprocess.run(command, shell=True, cwd=self.repo, check=True)
        self.assertEqual([p.name for p in (self.repo / STATE).iterdir()], ["appstore"])
        self.assertTrue((self.repo / STATE / "appstore/sha").exists())

    def test_a_commit_other_than_the_app_store_release_stops_the_script(self):
        (self.repo / STATE / "appstore").mkdir(parents=True)
        (self.repo / STATE / "appstore/sha").write_text("0" * 40 + "\n")
        result, output = self.run_script()
        self.assertStopped(result, output, "build")
        self.assertIn("Both channels ship the same commit", output)
        self.assertNotIn("xcodebuild", self.calls())

    def test_a_core_version_that_has_a_tag_is_refused(self):
        git(self.repo, "tag", f"core/{CORE}")
        full_env = {**os.environ, "PATH": f"{self.stubs}:{os.environ['PATH']}", "STUB_LOG": str(self.log)}
        result = subprocess.run(["scripts/release-mac.sh", "1.2.0", "--core-version", CORE], cwd=self.repo,
                                env=full_env, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(f"core/{CORE} exists", result.stderr)
        self.assertEqual((self.repo / "project.yml").read_text(), PROJECT)


if __name__ == "__main__":
    unittest.main()
