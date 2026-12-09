#!/bin/bash
# Makes the public cut: one commit on top of "Initial commit" of the public repo, in a new clone that shares no objects
# or remotes with this repo.
#
#   scripts/make-public-tree.sh [--skip-local-checks] <sha> <folder>
#
# The script clones the public repo into <folder> (a read, never a push), removes every file of its work tree, unpacks
# the paths of <sha> that scripts/public-paths.txt of <sha> allows, and copies prototypes/music/ and prototypes/techno/
# from the main checkout when <sha> does not hold them. It sets core.hooksPath to .githooks, copies
# Config/Signing.local.xcconfig and Config/private-patterns.local from the main checkout (the cut's .gitignore ignores
# them), commits with user.name and user.email of this repo's git config, and runs
# scripts/check-public.sh --commits origin/main..main in the new clone. It stops when either local file is missing.
#
# --skip-local-checks is only for a dry run before the owner has the local files: it copies neither file and runs the
# scan as a push to a fork, which skips the checks that need gitleaks or the local files and names them. Never use it
# for the cut that is pushed.
#
# TUNERR_PUBLIC_URL replaces the public repo's URL, for tests. The default comes from Config/release.env of <sha>.
set -euo pipefail

stop() {
    echo "make-public-tree.sh: $*" >&2
    exit 1
}

skip_local=0
if [ "${1:-}" = "--skip-local-checks" ]; then
    skip_local=1
    shift
fi
[ $# = 2 ] || stop "usage: scripts/make-public-tree.sh [--skip-local-checks] <sha> <folder>"
[ ! -e "$2" ] || stop "$2 exists already. Give a new folder."

repo=$(cd "${0%/*}/.." && pwd)
old() { git -C "$repo" "$@"; }
sha=$(old rev-parse --verify --quiet "$1^{commit}") || stop "$1 is not a commit of $repo"
main=$(old worktree list --porcelain | sed -n '1s/^worktree //p')
name=$(old config user.name) || stop "git config user.name is not set"
email=$(old config user.email) || stop "git config user.email is not set"
local_files=(Config/Signing.local.xcconfig Config/private-patterns.local)
if [ "$skip_local" = 0 ]; then
    for file in "${local_files[@]}"; do
        [ -f "$main/$file" ] || stop "$main/$file is missing. The scan of the cut needs it."
    done
fi

url=${TUNERR_PUBLIC_URL:-}
if [ -z "$url" ]; then
    slug=$(old show "$sha:Config/release.env" | sed -n 's/^TUNERR_PUBLIC_REPO=//p')
    [ -n "$slug" ] || stop "Config/release.env of $sha names no TUNERR_PUBLIC_REPO"
    url="https://github.com/$slug.git"
fi

# The allow list of the cut commit itself. Entries that the commit does not hold yet, such as ReleaseNotes/, are left out.
paths=()
while IFS= read -r entry; do
    entry=${entry%/}
    if old cat-file -e "$sha:$entry" 2>/dev/null; then paths+=("$entry"); fi
done < <(old show "$sha:scripts/public-paths.txt" | sed -e 's/[[:space:]]*$//' -e '/^#/d' -e '/^$/d')
[ "${#paths[@]}" -gt 0 ] || stop "scripts/public-paths.txt of $sha allows no path that the commit holds"

GIT_TERMINAL_PROMPT=0 git clone --quiet "$url" "$2"
folder=$(cd "$2" && pwd)
new() { git -C "$folder" "$@"; }
base=$(new rev-parse --verify --quiet origin/main) || stop "$url has no branch main"
[ "$(new rev-parse HEAD)" = "$base" ] || stop "the clone is not on main"

find "$folder" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
old --literal-pathspecs archive --format=tar "$sha" -- "${paths[@]}" | tar -x -f - -C "$folder"
for prototype in prototypes/music prototypes/techno; do
    [ -d "$folder/$prototype" ] && continue
    [ -d "$main/$prototype" ] || stop "$prototype is neither in $sha nor in the main checkout $main"
    mkdir -p "$folder/prototypes"
    rsync -a --exclude .DS_Store "$main/$prototype" "$folder/prototypes/"
done

new config core.hooksPath .githooks
[ "$(new config core.hooksPath)" = .githooks ] || stop "core.hooksPath of the clone is not .githooks"
if [ "$skip_local" = 0 ]; then
    for file in "${local_files[@]}"; do
        mkdir -p "$folder/${file%/*}"
        cp "$main/$file" "$folder/$file"
        new check-ignore --quiet "$file" || stop "the cut's .gitignore does not ignore $file"
    done
fi

new add -A
new -c user.name="$name" -c user.email="$email" commit --quiet -m "Add the Tunerr source code and specs"
[ "$(new rev-list --count origin/main..main)" = 1 ] || stop "the clone has more than one new commit"
[ -z "$(new status --porcelain --untracked-files=all)" ] || stop "git status of the clone is not clean"
echo "Made the cut of $sha in $folder: $(new ls-files | wc -l | tr -d ' ') files in one commit on top of $base."

cd "$folder"
if [ "$skip_local" = 0 ]; then
    scripts/check-public.sh --commits origin/main..main
else
    echo "make-public-tree.sh: --skip-local-checks: this is a dry run. Do not push this clone." >&2
    printf 'refs/heads/main %s refs/heads/main %s\n' "$(new rev-parse main)" "$base" |
        scripts/check-public.sh --push origin "dry run without the local checks"
fi
