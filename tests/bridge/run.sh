#!/bin/sh
# Tests of `luna bridge` (internals/specs/luna-bridge.md): tests/bridge/*_test.lua with `luna test`, an empty
# environment and a cache of their own. A plain Lua 5.1 compiled by the tests plays the engine.
# Usage: xmake smoke bridge   (or sh tests/bridge/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout 180 tests/bridge; then
    echo; echo "all bridge tests passed"
else
    echo; echo "bridge test(s) failed"; exit 1
fi
