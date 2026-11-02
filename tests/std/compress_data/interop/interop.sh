#!/bin/sh
# The real tools read what @std.compress makes (a manual check of the final
# checkpoint, internals/specs/std-compress.md): from the repository root,
#   docker run --rm -v "$PWD:/repo:ro" alpine:3.24 sh /repo/tests/std/compress_data/interop/interop.sh
# luna is static, so the repository's ./luna runs in the container as is.
set -u
set -o pipefail   # a tool that fails fails the check, even for empty input
apk add --no-cache gzip brotli zstd python3 >/dev/null
cd /repo
O=$(mktemp -d)
./luna run tests/std/compress_data/interop/make.lua "$O"
fails=0
check() {  # check <file> <original> <command…>: the command's stdout must be the original
    file=$1 original=$2; shift 2
    if "$@" < "$file" 2>/dev/null | cmp -s - "$original"; then :; else echo "FAIL: $file"; fails=$((fails + 1)); fi
}
pyd() { python3 -c "import sys, zlib; sys.stdout.buffer.write(zlib.decompress(sys.stdin.buffer.read(), int(sys.argv[1])))" "$1"; }
for f in "$O"/*; do
    b=$(basename "$f"); input=${b%%.*}
    case $input in text) orig=tests/std/compress_data/text.txt ;; random) orig=tests/std/compress_data/random.bin ;; empty) orig=tests/std/compress_data/empty.txt ;; esac
    case $b in
        *.gzip.*)    check "$f" "$orig" gzip -dc ;;
        *.zlib.*)    check "$f" "$orig" pyd 15 ;;
        *.deflate.*) check "$f" "$orig" pyd -15 ;;
        *.brotli.*)  check "$f" "$orig" brotli -dc ;;
        *.zstd.*)    check "$f" "$orig" zstd -qdc ;;
    esac
done
echo "$(ls "$O" | wc -l) files checked, $fails failed"
[ "$fails" -eq 0 ]
