#!/bin/sh
# scripts/ci/stable_mtime.sh <file> <record> - luna's runtime cache is keyed by the executable's size and
# mtime, and a relink writes the same bytes with a new mtime. If <file> has the bytes <record> remembers,
# give it back that mtime; else remember these. Lets the tests' cache survive a build that changed nothing.
set -eu
file="$1"; record="$2"
sum="$(sha256sum "$file" | cut -d' ' -f1)"
if [ -f "$record" ] && [ "$(sed -n 1p "$record")" = "$sum" ]; then
    touch -d "@$(sed -n 2p "$record")" "$file"
    echo "stable_mtime: $file unchanged, mtime restored"
else
    mkdir -p "$(dirname "$record")"
    printf '%s\n%s\n' "$sum" "$(stat -c %Y "$file")" > "$record"
    echo "stable_mtime: $file is new ($sum)"
fi
