#!/bin/bash
# The public-scan job of .github/workflows/ci.yml. It reads the event from the environment that the workflow sets:
#   EVENT           the GitHub event name
#   HEAD            the pull request's head commit, or the pushed commit
#   BASE_REF        a pull request's base branch
#   BASE            a push's before commit
#   DEFAULT_BRANCH  the repository's default branch
#   AUTHOR, OWNER   the pull request's author or the push's actor, and the repository owner
# A pull request is scanned from its merge base with origin/BASE_REF; without a merge base the job fails. A push is
# scanned from BASE, or from its merge base with origin/DEFAULT_BRANCH when BASE is empty, all zeros or unknown, or as
# the whole history when neither works. A scheduled or manual run scans the whole history. Every pull request and push
# then goes through scripts/ci-rule-files.sh: an error for a pull request by anyone but the owner, a warning otherwise.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

range=""
case "$EVENT" in
pull_request)
    if ! base=$(git merge-base "origin/$BASE_REF" "$HEAD"); then
        echo "::error::No merge base of origin/$BASE_REF and $HEAD, so the scan cannot find the new commits."
        exit 1
    fi
    range="$base..$HEAD"
    ;;
push)
    if [[ -n "$BASE" && ! "$BASE" =~ ^0+$ ]] && git cat-file -e "$BASE^{commit}" 2>/dev/null; then
        range="$BASE..$HEAD"
    elif base=$(git merge-base "origin/$DEFAULT_BRANCH" "$HEAD" 2>/dev/null); then
        echo "The push has no usable before commit, so the scan starts at the merge base with origin/$DEFAULT_BRANCH."
        range="$base..$HEAD"
    else
        echo "::warning::The push has no usable before commit and no merge base, so the scan checks the whole history."
    fi
    ;;
esac

status=0
if [ -n "$range" ]; then
    scripts/check-public.sh --ci "$range" || status=1
    names=$(git diff --no-renames --name-only "$range")
else
    scripts/check-public.sh --ci --all || status=1
    names=$(git log --no-renames --format= --name-only HEAD | sort -u)
fi

case "$EVENT" in
pull_request) printf '%s\n' "$names" | AUTHOR="$AUTHOR" scripts/ci-rule-files.sh || status=1 ;;
push) printf '%s\n' "$names" | AUTHOR="$OWNER" scripts/ci-rule-files.sh || status=1 ;;
esac
exit "$status"
