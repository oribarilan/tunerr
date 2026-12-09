#!/bin/bash
# Checks a Mac App Store build of Tunerr before it goes to Apple, as design.md decision 25 of
# openspec/changes/add-public-repo-and-releases describes. It stops at the first problem with a non-zero exit.
#
#   scripts/check-mac-appstore-app.sh <Tunerr.app>
#
# The app must hold no part of Sparkle: no Sparkle.framework, no XPC service, no link to Sparkle, no SU key in its
# Info.plist. It must be signed and sandboxed, with no entitlement but the sandbox and the two that the signature adds
# for the team and the app id, and hold what review needs: the category, the encryption answer, the privacy manifest
# and the 512 pt @2x app icon.
set -euo pipefail

stop() {
    echo "check-mac-appstore-app.sh: $*" >&2
    exit 1
}

[ $# -eq 1 ] || stop "usage: scripts/check-mac-appstore-app.sh <Tunerr.app>"
app=$1
plist="$app/Contents/Info.plist"
[ -f "$plist" ] || stop "$app is not an app bundle: it has no Contents/Info.plist"

pb() {
    /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null
}

# pb hides parse errors, so each property list is linted before pb reads it.
lint() {
    plutil -lint -s "$1" >/dev/null 2>&1 || stop "could not read ${2:-$1}: it is not a valid property list"
}

# The top-level keys of a property list, one on each line. The second argument names the list in a message.
plist_keys() {
    plutil -convert json -o - "$1" 2>/dev/null |
        python3 -I -c 'import json, sys; print("\n".join(json.load(sys.stdin)))' 2>/dev/null ||
        stop "could not read the keys of ${2:-$1}"
}
lint "$plist"

# Sparkle parts: any file named after Sparkle, any XPC service, and any link to the framework.
sparkle=$(find "$app" \( -iname '*sparkle*' -o -name '*.xpc' -o -name XPCServices \) -prune -print)
[ -z "$sparkle" ] || stop "the app holds Sparkle parts:
$sparkle"
name=$(pb CFBundleExecutable "$plist") || stop "Info.plist has no CFBundleExecutable"
executable="$app/Contents/MacOS/$name"
links=$(otool -L "$executable") || stop "could not read the links of $executable"
if grep -qi sparkle <<<"$links"; then stop "the app's executable links Sparkle"; fi

info_keys=$(plist_keys "$plist")
su_keys=$(grep -E '^SU' <<<"$info_keys" || true)
[ -z "$su_keys" ] || stop "Info.plist holds Sparkle keys:
$su_keys"

[[ $(pb LSApplicationCategoryType "$plist" || true) == public.app-category.* ]] ||
    stop "Info.plist has no LSApplicationCategoryType"
[ "$(pb ITSAppUsesNonExemptEncryption "$plist" || true)" = false ] ||
    stop "Info.plist does not set ITSAppUsesNonExemptEncryption to NO"

privacy="$app/Contents/Resources/PrivacyInfo.xcprivacy"
[ -f "$privacy" ] || stop "the app has no Contents/Resources/PrivacyInfo.xcprivacy"
plutil -lint -s "$privacy" || stop "$privacy is not a valid property list"

# App Store Connect refuses a Mac app whose asset catalog lacks the 512 pt @2x icon (ITMS-90236).
xcrun assetutil --info "$app/Contents/Resources/Assets.car" 2>/dev/null | python3 -I -c '
import json, sys
icons = [e for e in json.load(sys.stdin)[1:] if e.get("AssetType") == "Icon Image" and e.get("Name") == "AppIcon"]
sys.exit(0 if any(e.get("PixelWidth") == 1024 and e.get("Scale") == 2 for e in icons) else 1)
' || stop "the asset catalog has no AppIcon of 512 pt @2x"

entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null || true)
[ -n "$entitlements" ] || stop "the app is not signed, or its signature holds no entitlements"
file=$(mktemp)
trap 'rm -f "$file"' EXIT
printf '%s' "$entitlements" >"$file"
lint "$file" "the entitlements of $app"
[ "$(pb com.apple.security.app-sandbox "$file")" = true ] || stop "the app is not sandboxed"
# macOS/AppStore/Tunerr.entitlements holds the sandbox only. The signature adds the app id and the team.
allowed='com\.apple\.security\.app-sandbox|com\.apple\.application-identifier|com\.apple\.developer\.team-identifier'
entitlement_keys=$(plist_keys "$file" "the entitlements of $app")
others=$(grep -vxE "$allowed" <<<"$entitlement_keys" || true)
[ -z "$others" ] || stop "the app has entitlements other than the sandbox:
$others"

echo "check-mac-appstore-app.sh: $app has no Sparkle part and holds what the Mac App Store needs"
