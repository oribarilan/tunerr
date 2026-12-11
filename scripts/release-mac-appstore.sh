#!/bin/bash
# Uploads the Mac app to the Mac App Store, one step at a time. Run it again after each step.
#
#   scripts/release-mac-appstore.sh <version> [--core-version <x.y.z>] [--approve provisioning|upload|submit]
#
# Steps, as openspec/changes/add-public-repo-and-releases/design.md decision 25 describes them:
#   prepare   runs the prepare step of scripts/release-mac.sh, because one Mac version and build ship on both channels.
#   build     on a clean tree with ReleaseNotes/macos/<version>.md: the recordings checks, the lint, the full core
#             tests and the archive of the TunerrMacAppStore target.
#   verify    scripts/check-mac-appstore-app.sh on the archived app, and its version and build number.
#   export    the App Store package in the state folder, signed by Xcode for the App Store.
#   upload    (--approve upload) sends the archive to App Store Connect, with the account in Xcode's Accounts settings.
#   submit    (--approve submit) scripts/submit-appstore.py waits for the processed build, attaches it to the macOS
#             version with What's New from the notes, and submits it for review through the App Store Connect API,
#             with the key that Config/appstore-api.local names. The owner releases the approved version by hand.
#
# Xcode signs this build automatically. --approve provisioning lets Xcode create or update certificates and profiles
# in the developer account for that run; without it, no step changes the account. The upload runs only with
# --approve upload, and the submit only with --approve submit. Without the flag, the script prints the command with
# the flag and exits 0.
#
# The state is in build/release/macos-<version>-<build>/appstore/, inside the state folder of release-mac.sh, with
# the SHA of the release commit. A later run skips finished steps. It stops when HEAD is not that SHA, or not the SHA
# of the Developer ID release of the same version and build. It runs only in the main checkout with core.hooksPath
# set to .githooks. TUNERR_PRIVATE_DIR replaces the checkout of tunerr-private, for tests.
set -euo pipefail

stop() {
    echo "release-mac-appstore.sh: $*" >&2
    exit 1
}

say() {
    echo "release-mac-appstore.sh: $*"
}

usage="usage: scripts/release-mac-appstore.sh <version> [--core-version <x.y.z>] [--approve provisioning|upload|submit]"
semver='^[0-9]+\.[0-9]+\.[0-9]+$'
version=
core_version=
approve=
while [ $# -gt 0 ]; do
    case $1 in
    --core-version)
        [ $# -ge 2 ] || stop "$usage"
        core_version=$2
        shift 2
        ;;
    --approve)
        [ $# -ge 2 ] && [ -z "$approve" ] || stop "$usage. Give one --approve flag, for one step."
        approve=$2
        shift 2
        ;;
    -*) stop "$usage" ;;
    *)
        [ -z "$version" ] || stop "$usage"
        version=$1
        shift
        ;;
    esac
done
[[ $version =~ $semver ]] || stop "$usage. The version has the form MAJOR.MINOR.PATCH."
case $approve in
"" | provisioning | upload | submit) ;;
*) stop "$usage" ;;
esac

cd "${0%/*}/.."
# shellcheck source=scripts/release-lib.sh
. scripts/release-lib.sh
check_checkout

if [ "$(mac_setting MARKETING_VERSION)" != "$version" ]; then
    scripts/release-mac.sh "$version" ${core_version:+--core-version "$core_version"}
    say "after the commit, run: scripts/release-mac-appstore.sh $version"
    exit 0
fi
# As in release-mac.sh, the core version counts only in the prepare step.
[ -z "$core_version" ] || say "$version is prepared already, so this run ignores --core-version $core_version"

build=$(mac_setting CURRENT_PROJECT_VERSION)
release_state="build/release/macos-$version-$build"
notes="ReleaseNotes/macos/$version.md"
state="$release_state/appstore"
archive="$state/Tunerr.xcarchive"
app="$archive/Products/Applications/Tunerr.app"
finished() { [ -f "$state/$1.done" ]; }
finish() { touch "$state/$1.done"; }

# Lets Xcode change signing assets in the developer account only with its own flag.
provisioning=()
[ "$approve" != provisioning ] || provisioning=(-allowProvisioningUpdates)
signing_hint="If the log names a missing certificate or provisioning profile, let Xcode make it with:
  scripts/release-mac-appstore.sh $version --approve provisioning"

# The export step signed the same package for the App Store, so the signing works by the time of the upload.
upload_hint="the upload failed. Check that Xcode's Accounts settings hold the app's developer account, that App Store \
Connect has the app, and that it has no build $build of $version yet."

# The export options for the destination export or upload. Xcode keeps the build number of project.yml.
export_options() {
    cat >"$state/ExportOptions-$1.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>$1</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
EOF
}

pb() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null
}

step_build() {
    local dirty
    dirty=$(git status --porcelain)
    [ -z "$dirty" ] || stop "the working tree has changes. Commit or remove them first:
$dirty"
    # release-mac.sh needs the notes in the same commit, so both channels can ship it.
    [ -f "$notes" ] || stop "$notes is missing. Write the release notes for $version first."
    mkdir -p "$state"
    git rev-parse HEAD >"$state/sha"
    say "building $version ($build) for the Mac App Store from $(cat "$state/sha") in $state"
    python3 -I scripts/fetch-recordings.py --check || stop "the recordings differ from scripts/recordings.json"
    check_private_commit
    scripts/check-swift.sh
    (cd Core && swift test)
    xcodegen generate
    xcodebuild archive -scheme TunerrMacAppStore -configuration Release -destination 'generic/platform=macOS' \
        -archivePath "$archive" -clonedSourcePackagesDirPath build/SourcePackages ${provisioning[@]+"${provisioning[@]}"} ||
        stop "the archive failed. $signing_hint"
}

step_verify() {
    local plist="$app/Contents/Info.plist"
    [ -d "$app" ] || stop "$app is missing. Remove $state and run the build step again."
    scripts/check-mac-appstore-app.sh "$app"
    [ "$(pb CFBundleShortVersionString "$plist")" = "$version" ] || stop "the app's version is not $version"
    [ "$(pb CFBundleVersion "$plist")" = "$build" ] || stop "the app's build number is not $build"
}

step_export() {
    export_options export
    xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$state/ExportOptions-export.plist" \
        -exportPath "$state/export" ${provisioning[@]+"${provisioning[@]}"} || stop "the export failed. $signing_hint"
    [ -f "$state/export/Tunerr.pkg" ] || stop "the export wrote no $state/export/Tunerr.pkg"
}

step_upload() {
    export_options upload
    xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$state/ExportOptions-upload.plist" \
        -exportPath "$state/upload" || stop "$upload_hint"
}

step_submit() {
    local bundle_id
    bundle_id=$(pb CFBundleIdentifier "$app/Contents/Info.plist") ||
        stop "cannot read the bundle id of $app. Remove $state and run the build step again."
    python3 -I scripts/submit-appstore.py macos "$bundle_id" "$version" "$build" "$notes"
}

if [ -f "$release_state/sha" ] && [ "$(git rev-parse HEAD)" != "$(cat "$release_state/sha")" ]; then
    stop "HEAD is $(git rev-parse HEAD), but the Developer ID release of $version ($build) in $release_state recorded $(cat "$release_state/sha"). Both channels ship the same commit."
fi
if [ -f "$state/sha" ] && [ "$(git rev-parse HEAD)" != "$(cat "$state/sha")" ]; then
    stop "HEAD is $(git rev-parse HEAD), but the release state in $state recorded $(cat "$state/sha"). Go back to that commit, or remove $state to build this commit again."
fi
# Each step runs as a plain command, so errexit holds inside it: a failed command stops the script before the done mark.
if ! finished build; then
    step_build
    finish build
fi
if ! finished verify; then
    step_verify
    finish verify
fi
if ! finished export; then
    step_export
    finish export
fi
if ! finished upload; then
    if [ "$approve" != upload ]; then
        say "the next step, upload, sends the build to App Store Connect. When you are ready, run:"
        echo "  scripts/release-mac-appstore.sh $version --approve upload"
        exit 0
    fi
    step_upload
    finish upload
fi
if ! finished submit; then
    if [ "$approve" != submit ]; then
        say "the next step, submit, sends the build for review in App Store Connect. When you are ready, run:"
        echo "  scripts/release-mac-appstore.sh $version --approve submit"
        exit 0
    fi
    step_submit
    finish submit
fi

say "Tunerr for Mac $version ($build) is in review in App Store Connect."
echo "  After Apple approves it, release the version by hand in App Store Connect."
echo "  The tag macos/$version comes from the tag step of scripts/release-mac.sh on the same commit."
