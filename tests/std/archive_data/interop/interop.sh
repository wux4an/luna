#!/bin/sh
# The real tools read what @std.archive writes (a manual check of the final
# checkpoint, internals/specs/std-archive.md): GNU tar, bsdtar, Info-ZIP unzip
# and Python's zipfile list each archive and extract it, and what they
# extract must be the tree make.lua archived. From the repository root:
#   docker run --rm -v "$PWD:/repo:ro" alpine:3.24 sh /repo/tests/std/archive_data/interop/interop.sh
# luna is static, so the repository's ./luna runs in the container as is.
set -u
apk add --no-cache tar libarchive-tools unzip zstd python3 diffutils >/dev/null || exit 1
cd /repo
O=$(mktemp -d)
./luna run tests/std/archive_data/interop/make.lua "$O" || exit 1
fails=0 checks=0
same() {  # same <label> <dir>: the extracted dir holds the tree
    checks=$((checks + 1))
    if diff -r --no-dereference "$O/tree" "$2" >/dev/null 2>&1; then :; else
        echo "FAIL: $1"; diff -r --no-dereference "$O/tree" "$2" 2>&1 | head -5; fails=$((fails + 1))
    fi
}
ok() {  # ok <label> <command…>: the command succeeds
    label=$1; shift
    checks=$((checks + 1))
    if "$@" >/dev/null 2>&1; then :; else echo "FAIL: $label"; fails=$((fails + 1)); fi
}
for a in create.tar create.tar.gz create.tar.zst; do
    d=$(mktemp -d); ok "gnu tar $a" tar -xf "$O/$a" -C "$d"; same "gnu tar $a" "$d"
    d=$(mktemp -d); ok "bsdtar $a" bsdtar -xf "$O/$a" -C "$d"; same "bsdtar $a" "$d"
    [ "$a" = create.tar.zst ] && continue   # (Alpine's Python reads no zstd)
    d=$(mktemp -d); ok "python $a" python3 -c "import sys, tarfile; tarfile.open(sys.argv[1]).extractall(sys.argv[2], filter='tar')" "$O/$a" "$d"; same "python $a" "$d"
done
d=$(mktemp -d); ok "unzip -t create.zip" unzip -tq "$O/create.zip"
ok "unzip create.zip" unzip -q "$O/create.zip" -d "$d"; same "unzip create.zip" "$d"
d=$(mktemp -d); ok "bsdtar create.zip" bsdtar -xf "$O/create.zip" -C "$d"; same "bsdtar create.zip" "$d"
ok "python create.zip" python3 -c "
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); assert z.testzip() is None
assert {i.filename for i in z.infolist()} >= {'hello.txt', 'link', 'dir/sub/deep.txt', 'emptydir/'}" "$O/create.zip"
for a in stream.tar.gz stream.zip; do
    d=$(mktemp -d); ok "bsdtar $a" bsdtar -xf "$O/$a" -C "$d"
    checks=$((checks + 1))
    cmp -s "$d/random.bin" "$O/tree/random.bin" && cmp -s "$d/hello.txt" "$O/tree/hello.txt" || { echo "FAIL: content $a"; fails=$((fails + 1)); }
done
ok "unzip -t stream.zip" unzip -tq "$O/stream.zip"
ok "python stream.zip" python3 -c "import sys, zipfile; assert zipfile.ZipFile(sys.argv[1]).testzip() is None" "$O/stream.zip"
echo "$checks checks, $fails failed"
[ "$fails" -eq 0 ]
