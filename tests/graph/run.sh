#!/bin/sh
# Tests of `luna graph` (internals/specs/luna-graph.md): tests/graph/**/*_test.lua
# with `luna test`, an empty environment and a cache of their own.
# Usage: xmake smoke graph   (or sh tests/graph/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/graph)"
[ -n "$targets" ] || { echo "no graph test asked for"; exit 0; }

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout 300 $targets; then
    echo; echo "all graph tests passed"
else
    echo; echo "graph test(s) failed"; exit 1
fi
