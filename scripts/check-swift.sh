#!/bin/sh
# The lint and the 700-line check of all app Swift code. The pre-push hook and CI run it. Both read the working
# tree, so commit or stash other changes first. prototypes/ is reference code and is not checked.
cd "$(git rev-parse --show-toplevel)" || exit 1

SWIFT_PATHS="iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests TunerrMacTests"

# shellcheck disable=SC2086 # SWIFT_PATHS is a list of paths.
if ! xcrun swift-format lint --strict --recursive --parallel $SWIFT_PATHS; then
    echo "check-swift: swift-format found problems. Run 'swift format -i -r -p $SWIFT_PATHS', then fix what is left by hand." >&2
    exit 1
fi

# shellcheck disable=SC2086
long=$(git ls-files $SWIFT_PATHS | grep '\.swift$' | xargs wc -l | awk '$2 != "total" && $1 > 700')
if [ -n "$long" ]; then
    echo "check-swift: these Swift files are over 700 lines. Split them by responsibility:" >&2
    echo "$long" >&2
    exit 1
fi
