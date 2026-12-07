#!/bin/sh
# scripts/ci/release_pack.sh <tree> <version> <arch> <out dir>: packs an install of luna (`luna` and `lib/`) as
# <out dir>/luna-<version>-linux-<arch>.tar.gz, which holds one directory, luna-<version>-linux-<arch>/. The
# bytes depend only on the tree and the commit: sorted names, no owners, the commit's time, no gzip name.
set -eu
tree="$1"; version="$2"; arch="$3"; out="$4"
name="luna-$version-linux-$arch"
stage="$(mktemp -d)"
mkdir -p "$stage/$name" "$out"
cp -a "$tree/." "$stage/$name/"
cp LICENSE "$stage/$name/LICENSE"
for entry in "$stage/$name"/*; do echo "release_pack: $(basename "$entry")"; done
[ -x "$stage/$name/luna" ] && [ -d "$stage/$name/lib/luna" ] || { echo "release_pack: $tree is not an install of luna" >&2; exit 1; }
mtime="$(git log -1 --format=%cI)"
tar -C "$stage" --sort=name --owner=0 --group=0 --numeric-owner --mtime="$mtime" -cf - "$name" | gzip -n -6 > "$out/$name.tar.gz"
rm -rf "$stage"
ls -l "$out/$name.tar.gz"
