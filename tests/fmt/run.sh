#!/bin/sh
# Tests of `luna fmt` (internals/specs/luna-fmt.md):
# tests/fmt/*_test.lua with `luna test`, an empty environment and a cache
# of its own; 180 s a file, as each starts LuaLS several times.
# Usage: xmake smoke fmt   (or sh tests/fmt/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/fmt)"
[ -n "$targets" ] || { echo "no fmt test asked for"; exit 0; }

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout 180 $targets; then
    echo; echo "all fmt tests passed"
else
    echo; echo "fmt test(s) failed"; exit 1
fi
