#!/bin/bash
# The build-test job of .github/workflows/ci.yml. It needs no recordings, no signing and no secret.
# On any macOS: the lint, the 700-line check and the release script tests. On macOS 27 or later also: the core
# tests, both app builds, and a Mac Release build with TUNERR_UPDATES so the updater code compiles. On an older macOS,
# a note of the skipped steps goes in the job summary, and the job exits 0, so the required check never fails because
# of the runner.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

summary=${GITHUB_STEP_SUMMARY:-/dev/null}

scripts/check-swift.sh
# The release script uses macOS tools, so its tests run here, and the Linux scan job skips them.
python3 -I -m unittest discover -s scripts/tests -p test_release_mac.py

version=$(sw_vers -productVersion)
if [ "${version%%.*}" -lt 27 ]; then
    skipped="swift test, the iPhone build, the Mac build and the Mac Release build with TUNERR_UPDATES"
    echo "::warning::This runner has macOS $version. The core package needs macOS 27, so only the lint and the release script tests ran."
    {
        echo "### build-test ran the lint and the release script tests only"
        echo "This runner has macOS $version, and the core package needs macOS 27."
        echo "The lint, the 700-line check and the release script tests passed. Skipped: $skipped."
    } >> "$summary"
    exit 0
fi

(cd Core && swift test --skip tenMinutes)
# The workflow puts its pinned XcodeGen first on PATH.
xcodegen generate
xcodebuild -scheme Tunerr -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -scheme TunerrMac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
# shellcheck disable=SC2016 # xcodebuild expands $(inherited), not the shell.
xcodebuild -scheme TunerrMac -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) TUNERR_UPDATES' build
echo "### build-test ran every step on macOS $version" >> "$summary"
