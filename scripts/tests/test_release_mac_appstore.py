"""Tests of scripts/release-mac-appstore.sh and scripts/check-mac-appstore-app.sh in a throwaway repo.

Logging stubs replace xcodebuild, xcodegen, swift, otool, codesign and xcrun, so nothing builds, signs or reaches Apple.
The stub xcodebuild copies a template app into the archive, and logs each export with its destination. The checker
runs for real on that app. The scripts use macOS tools (PlistBuddy, plutil, ditto), so the tests run on macOS only.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from test_release_mac import PROJECT, git, stub

SCRIPTS = Path(__file__).resolve().parent.parent
REPO = SCRIPTS.parent
STATE = "build/release/macos-1.1.0-2/appstore"
APP = f"{STATE}/Tunerr.xcarchive/Products/Applications/Tunerr.app"

SANDBOX = """\
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>
"""

# The signature of a build for the App Store adds the app id and the team, which the checker allows.
SIGNED = """\
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.application-identifier</key><string>TEAM.app.tunerr.Tunerr</string>
<key>com.apple.developer.team-identifier</key><string>TEAM</string></dict></plist>
"""


def sandbox_and(extra: str) -> str:
    return SANDBOX.replace("<true/></dict>", f"<true/>{extra}</dict>")


SPARKLE_ENTITLEMENTS = sandbox_and("<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>"
                                   "<array><string>app.tunerr.Tunerr-spks</string></array>")

# The stub xcodebuild: an archive gets the template app, an export logs its destination and writes the package.
XCODEBUILD = """\
#!/bin/bash
echo "xcodebuild $*" >> "$STUB_LOG"
while [ $# -gt 0 ]; do case $1 in -archivePath) archive=$2;; -exportPath) out=$2;; -exportOptionsPlist) opts=$2;;
archive) action=archive;; esac; shift; done
if [ "${action:-}" = archive ]; then
    [ "${ARCHIVE_EXIT:-0}" = 0 ] || exit "$ARCHIVE_EXIT"
    mkdir -p "$archive/Products/Applications" && ditto "$APP_TEMPLATE" "$archive/Products/Applications/Tunerr.app"
    exit 0
fi
destination=$(/usr/libexec/PlistBuddy -c "Print :destination" "$opts")
echo "export destination $destination" >> "$STUB_LOG"
if [ "$destination" = upload ]; then exit "${UPLOAD_EXIT:-0}"; fi
mkdir -p "$out" && echo pkg > "$out/Tunerr.pkg"
"""

# The stub submit-appstore.py logs its arguments, so no request reaches App Store Connect.
SUBMIT = """\
import os, sys
with open(os.environ["STUB_LOG"], "a") as log:
    log.write("submit-appstore.py " + " ".join(sys.argv[1:]) + "\\n")
sys.exit(int(os.environ.get("SUBMIT_EXIT", "0")))
"""

ICONS = '[{}, {"AssetType": "Icon Image", "Name": "AppIcon", "PixelWidth": 1024, "Scale": 2}]'
SMALL_ICONS = '[{}, {"AssetType": "Icon Image", "Name": "AppIcon", "PixelWidth": 512, "Scale": 2}]'


@unittest.skipUnless(sys.platform == "darwin", "release-mac-appstore.sh runs on macOS only")
class ReleaseMacAppStoreTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.log = self.root / "calls.log"
        self.make_private_repo()
        self.make_repo()
        self.make_stubs()
        self.app = self.make_app(self.root / "Tunerr.app")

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
        for script in ("release-mac-appstore.sh", "release-mac.sh", "release-lib.sh", "check-mac-appstore-app.sh"):
            shutil.copy(SCRIPTS / script, repo / "scripts")
        shutil.copy(REPO / "Config/release.env", repo / "Config")
        (repo / "Core/Sources/Common/CoreVersion.swift").write_text(
            'enum CoreVersion {\n    static let current = "1.0.0"\n}\n')
        stub(repo / "scripts", "check-swift.sh", 'exit "${CHECK_SWIFT_EXIT:-0}"')
        (repo / "scripts/submit-appstore.py").write_text(SUBMIT)
        (repo / "scripts/fetch-recordings.py").write_text("print('All recordings agree with the manifest.')\n")
        (repo / "scripts/recordings.json").write_text(f'{{"commit": "{self.recordings_commit}", "files": []}}\n')
        (repo / "project.yml").write_text(PROJECT)
        (repo / "ReleaseNotes/macos/1.1.0.md").write_text("Tunerr is in the Mac App Store.\n")
        (repo / ".gitignore").write_text("build/\n")
        git(self.root, "init", "-q", str(repo))
        git(repo, "add", ".")
        git(repo, "commit", "-qm", "Release Tunerr for Mac 1.1.0")
        git(repo, "config", "core.hooksPath", ".githooks")

    def make_stubs(self):
        self.stubs = self.root / "stubs"
        self.stubs.mkdir()
        stub(self.stubs, "xcodebuild", XCODEBUILD)
        stub(self.stubs, "swift", 'exit "${SWIFT_EXIT:-0}"')
        stub(self.stubs, "xcodegen", "")
        stub(self.stubs, "otool", 'echo "/usr/lib/libSystem.B.dylib"')
        self.icons = self.root / "icons.json"
        self.icons.write_text(ICONS)
        stub(self.stubs, "xcrun", f'[ "$1" = assetutil ] && cat "{self.icons}"')
        self.entitlements = self.root / "entitlements.plist"
        self.entitlements.write_text(SANDBOX)
        stub(self.stubs, "codesign", f'case "$*" in *--entitlements*) cat "{self.entitlements}" ;; esac')

    def make_app(self, app: Path) -> Path:
        for folder in ("MacOS", "Resources"):
            (app / "Contents" / folder).mkdir(parents=True)
        (app / "Contents/MacOS/Tunerr").write_text("binary\n")
        (app / "Contents/Resources/Assets.car").write_text("car\n")
        subprocess.run(["plutil", "-create", "xml1", str(app / "Contents/Resources/PrivacyInfo.xcprivacy")], check=True)
        plist = app / "Contents/Info.plist"
        subprocess.run(["plutil", "-create", "xml1", str(plist)], check=True)
        for key, value in (("CFBundleExecutable", "Tunerr"), ("CFBundleIdentifier", "app.tunerr.Tunerr"),
                           ("CFBundleShortVersionString", "1.1.0"),
                           ("CFBundleVersion", "2"), ("LSApplicationCategoryType", "public.app-category.music")):
            subprocess.run(["plutil", "-insert", key, "-string", value, str(plist)], check=True)
        subprocess.run(["plutil", "-insert", "ITSAppUsesNonExemptEncryption", "-bool", "NO", str(plist)], check=True)
        return app

    def env(self, **env):
        return {**os.environ, "PATH": f"{self.stubs}:{os.environ['PATH']}", "STUB_LOG": str(self.log),
                "TUNERR_PRIVATE_DIR": str(self.root / "private"), "APP_TEMPLATE": str(self.app),
                "GIT_ALLOW_PROTOCOL": "file", **env}

    def run_script(self, *args, version="1.1.0", **env):
        self.log.write_text("")
        result = subprocess.run(["scripts/release-mac-appstore.sh", version, *args], cwd=self.repo,
                                env=self.env(**env), capture_output=True, text=True)
        return result, result.stdout + result.stderr

    def check(self, app: Path):
        result = subprocess.run(["scripts/check-mac-appstore-app.sh", str(app)], cwd=self.repo, env=self.env(),
                                capture_output=True, text=True)
        return result, result.stdout + result.stderr

    def done(self, step) -> bool:
        return (self.repo / STATE / f"{step}.done").exists()

    def calls(self) -> str:
        return self.log.read_text()

    def assertStopped(self, result, output, step):
        self.assertNotEqual(result.returncode, 0, output)
        self.assertFalse(self.done(step), f"{step}.done was written after a failure:\n{output}")

    def test_without_the_flag_it_exports_and_uploads_nothing(self):
        result, output = self.run_script()
        self.assertEqual(result.returncode, 0, output)
        self.assertTrue(self.done("build") and self.done("verify") and self.done("export"))
        self.assertIn("export destination export", self.calls())
        self.assertNotIn("export destination upload", self.calls())
        self.assertNotIn("-allowProvisioningUpdates", self.calls())
        self.assertIn("scripts/release-mac-appstore.sh 1.1.0 --approve upload", output)
        self.assertEqual((self.repo / STATE / "sha").read_text().strip(), git(self.repo, "rev-parse", "HEAD"))

    def test_the_upload_flag_uploads_once(self):
        self.run_script()
        result, output = self.run_script("--approve", "upload")
        self.assertEqual(result.returncode, 0, output)
        self.assertTrue(self.done("upload"))
        self.assertEqual(self.calls().count("export destination"), 1, self.calls())
        self.assertIn("export destination upload", self.calls())
        self.assertNotIn("xcodebuild archive", self.calls())
        self.assertIn("manageAppVersionAndBuildNumber</key>\n\t<false/>",
                      (self.repo / STATE / "ExportOptions-upload.plist").read_text())

    def test_without_the_submit_flag_it_prints_the_command_and_submits_nothing(self):
        self.run_script()
        self.run_script("--approve", "upload")
        result, output = self.run_script()
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("scripts/release-mac-appstore.sh 1.1.0 --approve submit", output)
        self.assertNotIn("submit-appstore.py", self.calls())
        self.assertFalse(self.done("submit"))

    def test_the_submit_flag_submits_once(self):
        self.run_script()
        self.run_script("--approve", "upload")
        result, output = self.run_script("--approve", "submit")
        self.assertEqual(result.returncode, 0, output)
        self.assertTrue(self.done("submit"))
        self.assertIn("submit-appstore.py macos app.tunerr.Tunerr 1.1.0 2 ReleaseNotes/macos/1.1.0.md\n", self.calls())
        self.assertNotIn("xcodebuild", self.calls())
        self.assertIn("release the version by hand in App Store Connect", output)
        self.assertIn("The tag macos/1.1.0 comes from the tag step", output)
        result, output = self.run_script()
        self.assertEqual(result.returncode, 0, output)
        self.assertNotIn("submit-appstore.py", self.calls())
        self.assertIn("is in review in App Store Connect", output)

    def test_a_failing_submit_stops_the_script(self):
        self.run_script()
        self.run_script("--approve", "upload")
        result, output = self.run_script("--approve", "submit", SUBMIT_EXIT="1")
        self.assertStopped(result, output, "submit")

    def test_a_sparkle_framework_in_the_archive_stops_the_script(self):
        (self.app / "Contents/Frameworks/Sparkle.framework").mkdir(parents=True)
        result, output = self.run_script("--approve", "upload")
        self.assertStopped(result, output, "verify")
        self.assertIn("Sparkle parts", output)
        self.assertNotIn("export destination", self.calls())

    def test_a_failing_lint_stops_the_build(self):
        result, output = self.run_script(CHECK_SWIFT_EXIT="1")
        self.assertStopped(result, output, "build")
        self.assertNotIn("xcodebuild", self.calls())

    def test_missing_release_notes_stop_the_build(self):
        git(self.repo, "rm", "-q", "ReleaseNotes/macos/1.1.0.md")
        git(self.repo, "commit", "-qm", "no notes")
        result, output = self.run_script()
        self.assertStopped(result, output, "build")
        self.assertIn("ReleaseNotes/macos/1.1.0.md is missing. Write the release notes for 1.1.0 first.", output)
        self.assertNotIn("xcodebuild", self.calls())

    def test_a_failing_archive_stops_and_names_the_provisioning_flag(self):
        result, output = self.run_script(ARCHIVE_EXIT="65")
        self.assertStopped(result, output, "build")
        self.assertIn("--approve provisioning", output)

    def test_a_failing_upload_stops_and_names_xcode_accounts_but_not_the_provisioning_flag(self):
        self.run_script()
        result, output = self.run_script("--approve", "upload", UPLOAD_EXIT="70")
        self.assertStopped(result, output, "upload")
        self.assertIn("the upload failed. Check that Xcode's Accounts settings hold the app's developer account", output)
        self.assertIn("no build 2 of 1.1.0 yet", output)
        self.assertNotIn("--approve provisioning", output)

    def test_an_archive_with_another_version_or_build_stops_the_verify_step(self):
        cases = {"CFBundleShortVersionString": ("1.0.9", "the app's version is not 1.1.0"),
                 "CFBundleVersion": ("3", "the app's build number is not 2")}
        for key, (value, message) in cases.items():
            with self.subTest(key):
                shutil.rmtree(self.repo / "build", ignore_errors=True)
                self.app = self.make_app(self.root / key / "Tunerr.app")
                subprocess.run(["plutil", "-replace", key, "-string", value, str(self.app / "Contents/Info.plist")],
                               check=True)
                result, output = self.run_script()
                self.assertStopped(result, output, "verify")
                self.assertIn(message, output)
                self.assertNotIn("export destination", self.calls())

    def test_the_provisioning_flag_lets_xcode_change_the_account_and_uploads_nothing(self):
        result, output = self.run_script("--approve", "provisioning")
        self.assertEqual(result.returncode, 0, output)
        self.assertEqual(self.calls().count("-allowProvisioningUpdates"), 2, self.calls())
        self.assertNotIn("export destination upload", self.calls())

    def test_a_commit_other_than_the_developer_id_release_stops_the_script(self):
        (self.repo / "build/release/macos-1.1.0-2").mkdir(parents=True)
        (self.repo / "build/release/macos-1.1.0-2/sha").write_text("0" * 40 + "\n")
        result, output = self.run_script()
        self.assertNotEqual(result.returncode, 0, output)
        self.assertIn("Both channels ship the same commit", output)
        self.assertNotIn("xcodebuild", self.calls())

    def test_a_core_version_for_a_prepared_version_is_named_as_ignored(self):
        result, output = self.run_script("--core-version", "1.1.0")
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("ignores --core-version", output)

    def test_a_new_version_runs_the_prepare_step_of_release_mac(self):
        result, output = self.run_script("--core-version", "1.1.0", version="1.2.0")
        self.assertEqual(result.returncode, 0, output)
        self.assertIn('MARKETING_VERSION: "1.2.0"\n        CURRENT_PROJECT_VERSION: "3"',
                      (self.repo / "project.yml").read_text())
        self.assertNotIn("xcodebuild", self.calls())

    def test_the_checker_passes_a_good_app(self):
        for name, entitlements in {"sandbox only": SANDBOX, "signed for the App Store": SIGNED}.items():
            with self.subTest(name):
                self.entitlements.write_text(entitlements)
                result, output = self.check(self.app)
                self.assertEqual(result.returncode, 0, output)

    def test_the_checker_stops_on_each_missing_or_sparkle_part(self):
        def plutil(*args):
            return lambda app: subprocess.run(["plutil", *args, str(app / "Contents/Info.plist")], check=True)

        cases = {
            "an XPC service": (lambda app: (app / "Contents/XPCServices/Downloader.xpc").mkdir(parents=True),
                               "Sparkle parts"),
            "an SU key": (plutil("-insert", "SUFeedURL", "-string", "https://example.invalid"),
                          "Sparkle keys:\nSUFeedURL"),
            "no category": (plutil("-remove", "LSApplicationCategoryType"), "no LSApplicationCategoryType"),
            "no encryption key": (plutil("-remove", "ITSAppUsesNonExemptEncryption"),
                                  "does not set ITSAppUsesNonExemptEncryption"),
            "no privacy manifest": (lambda app: (app / "Contents/Resources/PrivacyInfo.xcprivacy").unlink(),
                                    "no Contents/Resources/PrivacyInfo.xcprivacy"),
            "no 1024 px icon": (lambda app: self.icons.write_text(SMALL_ICONS), "no AppIcon of 512 pt @2x"),
        }
        for name, (change, message) in cases.items():
            with self.subTest(name):
                self.icons.write_text(ICONS)
                app = self.make_app(self.root / name / "Tunerr.app")
                change(app)
                result, output = self.check(app)
                self.assertNotEqual(result.returncode, 0, output)
                self.assertIn(message, output)

    def test_the_checker_stops_on_an_unsigned_or_unsandboxed_app(self):
        cases = {"unsigned": ("", "is not signed"),
                 "unsandboxed": (SANDBOX.replace("<true/>", "<false/>"), "is not sandboxed")}
        for name, (entitlements, message) in cases.items():
            with self.subTest(name):
                self.entitlements.write_text(entitlements)
                result, output = self.check(self.app)
                self.assertNotEqual(result.returncode, 0, output)
                self.assertIn(message, output)

    def test_the_checker_names_an_unreadable_property_list(self):
        broken = "<plist><dict><key>broken"
        for name in ("Info.plist", "entitlements"):
            with self.subTest(name):
                app = self.make_app(self.root / name / "Tunerr.app")
                if name == "Info.plist":
                    self.entitlements.write_text(SANDBOX)
                    (app / "Contents/Info.plist").write_text(broken)
                    message = f"could not read {app}/Contents/Info.plist"
                else:
                    self.entitlements.write_text(broken)
                    message = f"could not read the entitlements of {app}"
                result, output = self.check(app)
                self.assertNotEqual(result.returncode, 0, output)
                self.assertIn(message, output)
                self.assertNotIn("Traceback", output)

    def test_the_checker_stops_on_any_entitlement_but_the_sandbox(self):
        cases = {
            "com.apple.security.temporary-exception.mach-lookup.global-name": SPARKLE_ENTITLEMENTS,
            "com.apple.security.network.client": sandbox_and("<key>com.apple.security.network.client</key><true/>"),
            "com.apple.security.temporary-exception.files.absolute-path.read-only": sandbox_and(
                "<key>com.apple.security.temporary-exception.files.absolute-path.read-only</key>"
                "<array><string>/</string></array>"),
        }
        for key, entitlements in cases.items():
            with self.subTest(key):
                self.entitlements.write_text(entitlements)
                result, output = self.check(self.app)
                self.assertNotEqual(result.returncode, 0, output)
                self.assertIn(f"entitlements other than the sandbox:\n{key}", output)


if __name__ == "__main__":
    unittest.main()
