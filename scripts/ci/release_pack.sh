#!/bin/sh
# scripts/ci/release_pack.sh <tree> <version> <platform> <out dir>: packs an install of luna (`luna` or `luna.exe`,
# and `lib/`) as <out dir>/luna-<version>-<platform>.tar.gz (zip for Windows), which holds one directory,
# luna-<version>-<platform>/. <platform> is <os>-<arch>: linux-amd64, macos-arm64, windows-amd64... The bytes
# depend only on the tree and the commit: sorted names, no owners, the commit's time, no gzip name.
set -eu
tree="$1"; version="$2"; platform="$3"; out="$4"
name="luna-$version-$platform"
case "$platform" in
    windows-*) exe=luna.exe ;;
    *) exe=luna ;;
esac
stage="$(mktemp -d)"
mkdir -p "$stage/$name" "$out"
out="$(cd "$out" && pwd)"
cp -a "$tree/." "$stage/$name/"
cp LICENSE "$stage/$name/LICENSE"
for entry in "$stage/$name"/*; do echo "release_pack: $(basename "$entry")"; done
[ -f "$stage/$name/$exe" ] && [ -d "$stage/$name/lib/luna" ] || { echo "release_pack: $tree is not an install of luna" >&2; exit 1; }
mtime="$(git log -1 --format=%cI)"
case "$platform" in
    windows-*)
        # (an archive without links, as checked: zip -9, names sorted, one time for every entry, no extra attributes)
        command -v zip >/dev/null 2>&1 || { sudo apt-get update -qq && sudo apt-get install -y --no-install-recommends zip; }
        find "$stage/$name" -exec touch -h -d "$mtime" {} +
        rm -f "$out/$name.zip"
        (cd "$stage" && find "$name" | LC_ALL=C sort | TZ=UTC zip -X -9 -q "$out/$name.zip" -@)
        ls -l "$out/$name.zip"
        ;;
    *)
        tar -C "$stage" --sort=name --owner=0 --group=0 --numeric-owner --mtime="$mtime" -cf - "$name" | gzip -n -6 > "$out/$name.tar.gz"
        ls -l "$out/$name.tar.gz"
        ;;
esac
rm -rf "$stage"
