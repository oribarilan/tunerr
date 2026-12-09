#!/bin/sh
# The pre-publish scan. It checks commits from git objects for secrets, personal data, recordings and private paths.
#
#   scripts/check-public.sh --push <remote> <url>   the pre-push hook: the pushed refs come on stdin
#   scripts/check-public.sh --commits <range>       a commit range, such as the cut: origin/main..main
#   scripts/check-public.sh --ci <range> | --all    CI: only the checks that need no local data
#   scripts/check-public.sh --path <file>           one file in the working tree, such as a draft
#
# A push to oribarilan/tunerr and --commits stop when gitleaks, Config/Signing.local.xcconfig or
# Config/private-patterns.local of the main checkout is missing. Other pushes and --path skip those checks and name them.
exec python3 -I "${0%/*}/check-public.py" "$@"
