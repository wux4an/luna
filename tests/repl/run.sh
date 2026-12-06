#!/bin/sh
# Tests of `luna -e`, `luna -` and the REPL (internals/specs/luna-repl.md): tests/repl/*_test.lua
# with `luna test`, an empty environment and a cache of their own.
# Usage: xmake smoke repl   (or sh tests/repl/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/repl)"
[ -n "$targets" ] || { echo "no repl test asked for"; exit 0; }

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout 120 $targets; then
    echo; echo "all repl tests passed"
else
    echo; echo "repl test(s) failed"; exit 1
fi
