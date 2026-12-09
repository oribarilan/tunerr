#!/bin/bash
# The files that CI flags: the scan's rules and code, the Swift check, the hooks, the workflows and the CI scripts.
# A change to any of them can quietly open the scan or a check. The script reads file names, one on each line, from
# stdin, or with --pull <owner/repo> <number> the file names of that pull request from the GitHub API, old names of
# renamed files included. With --pull it fails when CHANGED_FILES, the pull request's file count from the event, is
# over 3000, the most that the API lists, or differs from the number of files that the API returned. It prints the
# flagged names. Then, with AUTHOR and OWNER in the environment, it writes an
# error and exits 1 when AUTHOR is not OWNER, or a warning and exits 0 when AUTHOR is OWNER.
set -euo pipefail

if [ "${1:-}" = --pull ]; then
    rows=$(gh api "repos/$2/pulls/$3/files" --paginate --jq '.[] | [.filename, (.previous_filename // "")] | @tsv')
    count=$(grep -c . <<<"$rows" || true)
    expected=${CHANGED_FILES:?CHANGED_FILES must hold the file count of the pull request}
    if [ "$expected" -gt 3000 ]; then
        echo "::error::The pull request changes $expected files. The API lists at most 3000, so this check cannot see them all."
        exit 1
    fi
    if [ "$count" != "$expected" ]; then
        echo "::error::The API returned $count files, but the pull request changes $expected."
        exit 1
    fi
    names=$(tr '\t' '\n' <<<"$rows")
else
    names=$(cat)
fi

is_flagged() {
    case "$1" in
    scripts/public-paths.txt | scripts/check-public.allow | .gitleaks.toml | scripts/check-public.sh | \
        scripts/check-public.py | scripts/recorded_scenes.py | scripts/recordings.json | scripts/check-swift.sh | \
        scripts/ci-*.sh | .githooks/* | .github/*) return 0 ;;
    esac
    return 1
}

flagged=$(while IFS= read -r name; do if is_flagged "$name"; then echo "$name"; fi; done <<<"$names" | sort -u)
[ -n "$flagged" ] || exit 0

list=$(echo "$flagged" | tr '\n' ' ')
if [ "$AUTHOR" = "$OWNER" ]; then
    echo "::warning::This change edits files that CI flags: ${list}Check that the scan and the checks are still as strict."
else
    echo "::error::This change edits files that CI flags: ${list}Only the repository owner changes these files."
    exit 1
fi
