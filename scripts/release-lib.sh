# shellcheck shell=bash
# Shared parts of the Mac release scripts, release-mac.sh and release-mac-appstore.sh. Each script defines stop and
# say, changes to the repository root, and then sources this file.

# The release scripts run only in the main checkout, where Config/Signing.local.xcconfig is, and only with the
# pre-push scan turned on.
check_checkout() {
    [ "$(git rev-parse --absolute-git-dir)" = "$(cd "$(git rev-parse --git-common-dir)" && pwd)" ] ||
        stop "run this in the main checkout, not in a linked worktree. Config/Signing.local.xcconfig is only there."
    [ "$(git config core.hooksPath || true)" = .githooks ] ||
        stop "core.hooksPath is not .githooks, so the pre-push scan would not run. Run: git config core.hooksPath .githooks"
}

# The value of a setting in the TunerrMac target of project.yml, without quotes. The Mac App Store target takes the
# version and the build from there too.
mac_setting() {
    awk -v key="$1:" '/^  TunerrMac:/ { t = 1; next } t && /^  [^ ]/ { t = 0 } t && $1 == key { gsub(/"/, "", $2); print $2; exit }' project.yml
}

# The pinned recordings commit must be on main of tunerr-private, or a release could hold audio no one can fetch.
check_private_commit() {
    local commit private
    commit=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["commit"])' scripts/recordings.json)
    [ -n "$commit" ] || stop "scripts/recordings.json pins no commit of tunerr-private"
    private=${TUNERR_PRIVATE_DIR:-.private}
    GIT_TERMINAL_PROMPT=0 GIT_ASKPASS='' GIT_SSH_COMMAND='ssh -o BatchMode=yes' GCM_INTERACTIVE=never \
        git -C "$private" fetch --quiet origin main || stop "could not fetch main of tunerr-private into $private"
    git -C "$private" merge-base --is-ancestor "$commit" origin/main 2>/dev/null ||
        stop "the recordings commit $commit that scripts/recordings.json pins is not on origin/main of tunerr-private. Push it first."
}
