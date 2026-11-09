#!/bin/sh
# Unit tests of the `luna build` pipeline (tests/build/unit/, with
# @std.test), run with `luna test`, with an empty environment and a
# temporary cache.
# build.lua's tests (tests/build/script/) share the tests' build cache.
# Usage: xmake smoke   (or sh tests/build/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"

shared="${LUNA_TEST_CACHE:-$root/build/tests/cache}" # shared by the tests (tests/README.md)
mkdir -p "$shared"
if env -i LUNA_CACHE_DIR="$cache" "$luna" test tests/build/unit &&
    env -i LUNA_CACHE_DIR="$shared" "$luna" test tests/build/script; then
    echo; echo "all build tests passed"
else
    echo; echo "build test(s) failed"; exit 1
fi
