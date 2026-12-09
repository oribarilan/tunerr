#!/bin/bash
# Owner only. Makes the links of the main checkout into .private/, the checkout of tunerr-private: research and
# showcases, and prototypes/README.md and each private prototype folder next to the public prototypes/music and
# prototypes/techno. The links are relative, so they keep working when the clone moves, and .gitignore lists them.
# The script works on the main checkout also when it runs in a linked worktree. A second run changes nothing. It never
# replaces a real file or folder: it stops before it makes any link when one is in the way.
set -euo pipefail
shopt -s nullglob

main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
cd "$main"
if [ ! -d .private/notes ] || [ ! -d .private/prototypes ]; then
    echo "link-private.sh: $main/.private is not a checkout of tunerr-private. Clone it first:" >&2
    echo "  git clone https://github.com/oribarilan/tunerr-private.git .private" >&2
    exit 1
fi

# Each link as "<path> <target>", with the target relative to the folder of the path.
links=()
for name in research showcases; do
    if [ -e ".private/notes/$name" ]; then links+=("$name .private/notes/$name"); fi
done
for entry in .private/prototypes/*; do
    name=${entry##*/}
    case "$name" in music | techno) continue ;; esac
    links+=("prototypes/$name ../.private/prototypes/$name")
done

if [ "${#links[@]}" = 0 ]; then
    echo "link-private.sh: .private/ has nothing to link."
    exit 0
fi

blocked=0
for pair in "${links[@]}"; do
    path=${pair%% *}
    if [ -e "$path" ] && [ ! -L "$path" ]; then
        echo "link-private.sh: $path is a real file or folder. Move it into .private/ or away, then run again." >&2
        blocked=1
    fi
done
[ "$blocked" = 0 ] || exit 1

mkdir -p prototypes
changed=0
for pair in "${links[@]}"; do
    path=${pair%% *}
    target=${pair#* }
    [ -L "$path" ] && [ "$(readlink "$path")" = "$target" ] && continue
    ln -sfn "$target" "$path"
    echo "linked $path -> $target"
    changed=1
done
[ "$changed" = 1 ] || echo "All links are in place."
