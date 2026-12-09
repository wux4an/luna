#!/bin/sh
# Tests of `luna doc` (internals/specs/luna-doc.md): tests/doc/*_test.lua with
# `luna test`, an empty environment and a cache of its own; fixtures in
# tests/doc/fixtures/, snapshots in tests/doc/__snapshots__/.
# Usage: xmake smoke doc   (or sh tests/doc/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
# (LuaLS is several times slower on Windows and on the Intel macOS runner: a file of tests gets three times the time there)
timeout=600
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*|Darwin) timeout=$((600 * 3)) ;; esac
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/doc)"
[ -n "$targets" ] || { echo "no doc test asked for"; exit 0; }

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout "$timeout" $targets; then
    echo; echo "all doc tests passed"
else
    echo; echo "doc test(s) failed"; exit 1
fi
