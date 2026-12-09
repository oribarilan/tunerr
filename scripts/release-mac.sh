#!/bin/bash
# Releases the Mac app through a draft GitHub release, one step at a time. Run it again after each step.
#
#   scripts/release-mac.sh <version> [--core-version <x.y.z>] [--approve notarize|tag|release]
#
# Steps, as openspec/changes/add-public-repo-and-releases/design.md decision 18 describes them:
#   prepare   sets MARKETING_VERSION and the next CURRENT_PROJECT_VERSION of the TunerrMac target, and the core version
#             when Core/ changed since the newest core/* tag. It prints the commit command and commits nothing.
#   build     on a clean tree with ReleaseNotes/macos/<version>.md: the recordings checks, the lint, the full core
#             tests, the archive and the Developer ID export.
#   verify    the Sparkle key, the updater, the entitlements, the hardened runtime, the feed address and the build
#             number of the exported app.
#   notarize  (--approve notarize) notarizes and staples the app, then the signed disk image.
#   feed      writes the signed appcast.xml with the release notes.
#   tag       (--approve tag) tags macos/<version>, and core/<version> when the core version is new, and pushes them.
#   release   (--approve release) creates the draft GitHub release with the disk image and the feed.
# Then it prints the publish commands and runs none of them.
#
# A step that sends data to Apple or GitHub runs only with its own --approve flag. Without it, the script prints the
# command with the flag and exits 0. The state of each step is in build/release/macos-<version>-<build>/ with the SHA
# of the release commit. A later run skips finished steps, and stops when HEAD is not that SHA, or not the SHA that
# the Mac App Store release of the same version and build recorded in its appstore/ folder.
#
# It runs only in the main checkout, where Config/Signing.local.xcconfig is, and only with core.hooksPath set to
# .githooks. TUNERR_SPARKLE_BIN replaces the folder of Sparkle's tools, and TUNERR_PRIVATE_DIR the checkout of
# tunerr-private, for tests.
set -euo pipefail
# grep -q reads here-strings, not pipes: with pipefail, a writer that grep -q stops early would fail the check.

stop() {
    echo "release-mac.sh: $*" >&2
    exit 1
}

say() {
    echo "release-mac.sh: $*"
}

usage="usage: scripts/release-mac.sh <version> [--core-version <x.y.z>] [--approve notarize|tag|release]"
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
[ -z "$core_version" ] || [[ $core_version =~ $semver ]] || stop "the core version has the form MAJOR.MINOR.PATCH"
case $approve in
"" | notarize | tag | release) ;;
*) stop "$usage" ;;
esac

cd "${0%/*}/.."
# shellcheck source=scripts/release-lib.sh
. scripts/release-lib.sh
check_checkout

# shellcheck disable=SC1091 # plain assignments: the repo slugs and the notary profile name
. Config/release.env
sparkle_bin=${TUNERR_SPARKLE_BIN:-build/SourcePackages/artifacts/sparkle/Sparkle/bin}
public_url="https://github.com/$TUNERR_PUBLIC_REPO"
feed_url="$public_url/releases/latest/download/appcast.xml"
notes="ReleaseNotes/macos/$version.md"
core_file=Core/Sources/Common/CoreVersion.swift

# Changes one setting in the TunerrMac target of project.yml, and nothing else.
set_mac_setting() {
    awk -v key="$1:" -v value="$2" '
        /^  TunerrMac:/ { t = 1 } t && /^  [^ ]/ && !/^  TunerrMac:/ { t = 0 }
        t && $1 == key { sub(/:.*/, ": \"" value "\"") } { print }' project.yml >project.yml.new
    mv project.yml.new project.yml
}

prepare() {
    local build core_tag
    build=$(($(mac_setting CURRENT_PROJECT_VERSION) + 1))
    core_tag=$(git tag -l 'core/*' --sort=-v:refname | head -n 1)
    if [ -n "$core_version" ] && git rev-parse -q --verify "refs/tags/core/$core_version" >/dev/null; then
        stop "the tag core/$core_version exists already. Give a new core version."
    fi
    if [ -z "$core_tag" ]; then
        [ -n "$core_version" ] || stop "no core/* tag exists, so this first release needs --core-version <x.y.z>"
    elif ! git diff --quiet "$core_tag" -- Core/Sources Core/Package.swift; then
        [ -n "$core_version" ] || stop "Core/ changed since $core_tag. Give the new core version with --core-version <x.y.z>."
    fi
    set_mac_setting MARKETING_VERSION "$version"
    set_mac_setting CURRENT_PROJECT_VERSION "$build"
    if [ -n "$core_version" ]; then
        sed -i '' "s/static let current = \".*\"/static let current = \"$core_version\"/" "$core_file"
    fi
    xcodegen generate
    say "prepared Tunerr for Mac $version, build $build. Commit it, then run the script again:"
    echo "  git commit -m 'Release Tunerr for Mac $version' project.yml $core_file"
    echo "  scripts/release-mac.sh $version"
}

if [ "$(mac_setting MARKETING_VERSION)" != "$version" ]; then
    prepare
    exit 0
fi

build=$(mac_setting CURRENT_PROJECT_VERSION)
state="build/release/macos-$version-$build"
app="$state/export/Tunerr.app"
dmg="$state/Tunerr-$version.dmg"
feed="$state/feed"
# The release notes of the release commit, which the build step copies here.
state_notes="$state/notes.md"
# Removes the Developer ID state and keeps appstore/, the record and commit lock of the Mac App Store release.
reset="Remove the Developer ID state and keep $state/appstore with:
  find $state -mindepth 1 -maxdepth 1 ! -name appstore -exec rm -rf {} +"
finished() { [ -f "$state/$1.done" ]; }
finish() { touch "$state/$1.done"; }

# Stops before an outward step unless its flag opened it.
approved() {
    [ "$approve" = "$1" ] && return 0
    say "the next step, $1, sends data out. When you are ready, run:"
    echo "  scripts/release-mac.sh $version --approve $1"
    exit 0
}

pb() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null
}

# The feed is the asset of the newest GitHub release, so that release must be a Mac release. With no release, it passes.
check_latest_release() {
    local tag
    if ! tag=$(gh release view --repo "$TUNERR_PUBLIC_REPO" --json tagName --jq .tagName 2>"$state/gh.err"); then
        grep -q "release not found" "$state/gh.err" || stop "gh could not read the newest release: $(cat "$state/gh.err")"
        return 0
    fi
    [[ $tag == macos/* ]] || stop "the newest GitHub release is $tag, not a macos/* tag. Only Mac releases may be GitHub releases."
}

step_build() {
    local dirty
    dirty=$(git status --porcelain)
    [ -z "$dirty" ] || stop "the working tree has changes. Commit or remove them first:
$dirty"
    [ -f "$notes" ] || stop "$notes is missing. Write the release notes for $version first."
    mkdir -p "$state"
    git rev-parse HEAD >"$state/sha"
    git show "HEAD:$notes" >"$state_notes"
    say "building $version ($build) from $(cat "$state/sha") in $state"
    python3 -I scripts/fetch-recordings.py --check || stop "the recordings differ from scripts/recordings.json"
    check_private_commit
    scripts/check-swift.sh
    (cd Core && swift test)
    xcodegen generate
    xcodebuild archive -scheme TunerrMac -configuration Release -destination 'generic/platform=macOS' \
        -archivePath "$state/Tunerr.xcarchive" -clonedSourcePackagesDirPath build/SourcePackages
    cat >"$state/ExportOptions.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
</dict>
</plist>
EOF
    xcodebuild -exportArchive -archivePath "$state/Tunerr.xcarchive" -exportOptionsPlist "$state/ExportOptions.plist" \
        -exportPath "$state/export"
}

step_verify() {
    local plist="$app/Contents/Info.plist" app_key keychain_key bundle entitlements published restore
    restore="Restore the key backup with \"$sparkle_bin/generate_keys\" --account tunerr -f <backup file>. Never make a new key, and never change SUPublicEDKey: every installed copy trusts only that key."
    [ -d "$app" ] || stop "$app is missing. $reset
Then run the build step again."
    app_key=$(pb SUPublicEDKey "$plist" || true)
    # -p only reads the key. Plain generate_keys would make a new key when none is found, so this script never runs it.
    keychain_key=$("$sparkle_bin/generate_keys" --account tunerr -p 2>/dev/null) || stop "the keychain has no Sparkle key. $restore"
    [ "$app_key" = "$keychain_key" ] ||
        stop "SUPublicEDKey of the app ($app_key) differs from the keychain key ($keychain_key). $restore"
    if ! grep -q 'Sparkle.framework' <<<"$(otool -L "$app/Contents/MacOS/Tunerr")" ||
        ! grep -q 'SPUStandardUpdaterController' <<<"$(nm -u "$app/Contents/MacOS/Tunerr")"; then
        stop "the app has no updater. Config/Signing.local.xcconfig must set TUNERR_UPDATES for Release."
    fi
    entitlements="$state/entitlements.plist"
    codesign -d --entitlements - --xml "$app" >"$entitlements" 2>/dev/null || stop "could not read the app's entitlements"
    bundle=$(pb CFBundleIdentifier "$plist")
    [ "$(pb com.apple.security.app-sandbox "$entitlements")" = true ] || stop "the app is not sandboxed"
    for name in "$bundle-spks" "$bundle-spki"; do
        grep -qF -- "$name" <<<"$(pb com.apple.security.temporary-exception.mach-lookup.global-name "$entitlements")" ||
            stop "the app's entitlements lack the mach-lookup name $name that Sparkle's installer needs"
    done
    for name in com.apple.security.network.client com.apple.security.network.server com.apple.security.get-task-allow; do
        if pb "$name" "$entitlements" >/dev/null; then stop "the app has the entitlement $name"; fi
    done
    grep -q '^CodeDirectory.*flags=.*runtime' <<<"$(codesign -dv "$app" 2>&1)" ||
        stop "the app has no hardened runtime. Config/Signing.local.xcconfig must set ENABLE_HARDENED_RUNTIME for Release."
    [ "$(pb SUFeedURL "$plist")" = "$feed_url" ] || stop "SUFeedURL of the app is not $feed_url"
    check_latest_release
    case $(curl -sSL -o "$state/published-appcast.xml" -w '%{http_code}' "$feed_url") in
    200)
        published=$(sed -n 's:.*<sparkle\:version>\([0-9]*\)</sparkle\:version>.*:\1:p' "$state/published-appcast.xml" | head -n 1)
        [ -n "$published" ] || stop "the published feed $feed_url names no sparkle:version"
        [ "$(pb CFBundleVersion "$plist")" -gt "$published" ] ||
            stop "build $(pb CFBundleVersion "$plist") is not greater than build $published of the published feed"
        ;;
    404) say "no published feed yet, so any build number is new" ;;
    *) stop "could not read the published feed $feed_url" ;;
    esac
}

step_notarize() {
    local folder="$state/dmg"
    ditto -c -k --keepParent "$app" "$state/Tunerr.zip"
    xcrun notarytool submit "$state/Tunerr.zip" --keychain-profile "$TUNERR_NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    rm -rf "$folder"
    mkdir -p "$folder"
    ditto "$app" "$folder/Tunerr.app"
    ln -s /Applications "$folder/Applications"
    hdiutil create -volname Tunerr -srcfolder "$folder" -format UDZO -ov "$dmg"
    codesign --timestamp --sign "Developer ID Application" "$dmg"
    xcrun notarytool submit "$dmg" --keychain-profile "$TUNERR_NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$app"
    xcrun stapler validate "$dmg"
    spctl -a -vv "$app"
    spctl -a -t open --context context:primary-signature -v "$dmg"
}

# Only the new disk image and its notes, so the feed has one item. generate_appcast signs it with the keychain key.
step_feed() {
    local prefix="$public_url/releases/download/macos/$version/" text check
    [ -f "$state_notes" ] || stop "$state_notes is missing. $reset
Then run the build step again."
    rm -rf "$feed"
    mkdir -p "$feed"
    cp "$dmg" "$feed/"
    cp "$state_notes" "$feed/Tunerr-$version.md"
    "$sparkle_bin/generate_appcast" --account tunerr --download-url-prefix "$prefix" \
        --embed-release-notes --maximum-deltas 0 --link "$public_url" "$feed"
    [ -f "$feed/appcast.xml" ] || stop "generate_appcast wrote no $feed/appcast.xml"
    text=$(cat "$feed/appcast.xml")
    for check in "<sparkle:version>$build</sparkle:version>" "sparkle:edSignature=" "<!-- sparkle-signatures:" \
        "<sparkle:minimumSystemVersion>" "url=\"${prefix}Tunerr-$version.dmg\"" "<description"; do
        grep -qF -- "$check" <<<"$text" || stop "$feed/appcast.xml lacks $check. Check the Sparkle key and the notes."
    done
}

# The tags go on the recorded commit. core/<version> comes along when no tag has the core version yet. The list is
# kept, so a push that failed pushes the same tags again.
step_tag() {
    local sha core tag push_url public_repo
    sha=$(cat "$state/sha")
    # GitHub names ignore case. The push URL is where the tags go.
    push_url=$(git remote get-url --push origin | tr '[:upper:]' '[:lower:]')
    public_repo=$(tr '[:upper:]' '[:lower:]' <<<"$TUNERR_PUBLIC_REPO")
    [[ $push_url =~ [:/]$public_repo(\.git)?$ ]] || stop "origin does not push to $public_url"
    if [ ! -f "$state/tags" ]; then
        echo "macos/$version" >"$state/tags"
        core=$(git show "$sha:$core_file" | sed -n 's/.*static let current = "\(.*\)".*/\1/p')
        git rev-parse -q --verify "refs/tags/core/$core" >/dev/null || echo "core/$core" >>"$state/tags"
    fi
    while read -r tag; do
        if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
            [ "$(git rev-parse "$tag^{commit}")" = "$sha" ] || stop "the tag $tag exists on another commit"
        else
            git tag "$tag" "$sha"
        fi
    done <"$state/tags"
    # shellcheck disable=SC2046 # one refspec per tag
    git push origin $(sed 's|^|refs/tags/|' "$state/tags")
}

step_release() {
    check_latest_release
    gh release create "macos/$version" --repo "$TUNERR_PUBLIC_REPO" --draft --verify-tag --title "Tunerr $version" \
        --notes-file "$state_notes" "$dmg" "$feed/appcast.xml"
}

if [ -f "$state/sha" ] && [ "$(git rev-parse HEAD)" != "$(cat "$state/sha")" ]; then
    stop "HEAD is $(git rev-parse HEAD), but the release state in $state recorded $(cat "$state/sha"). Go back to that commit, or build this commit again. $reset"
fi
if [ -f "$state/appstore/sha" ] && [ "$(git rev-parse HEAD)" != "$(cat "$state/appstore/sha")" ]; then
    stop "HEAD is $(git rev-parse HEAD), but the Mac App Store release of $version ($build) in $state/appstore recorded $(cat "$state/appstore/sha"). Both channels ship the same commit. Go back to that commit, or release this commit as a new version."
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
if ! finished notarize; then
    approved notarize
    step_notarize
    finish notarize
fi
if ! finished feed; then
    step_feed
    finish feed
fi
if ! finished tag; then
    approved tag
    step_tag
    finish tag
fi
if ! finished release; then
    approved release
    step_release
    finish release
fi

say "the draft release macos/$version is ready. Publish it by hand, in this order:"
echo "  1. As a pre-release, which releases/latest ignores:"
echo "     gh release edit macos/$version --repo $TUNERR_PUBLIC_REPO --draft=false --prerelease"
echo "  2. Check that both addresses answer:"
echo "     curl -I $public_url/releases/download/macos/$version/Tunerr-$version.dmg"
echo "     curl -I $public_url/releases/download/macos/$version/appcast.xml"
echo "  3. Mark it as the latest release, which starts the updates:"
echo "     gh release edit macos/$version --repo $TUNERR_PUBLIC_REPO --prerelease=false --latest"
echo "  Then download the disk image, open Tunerr from it, and check that Check for Updates… says it is up to date."
