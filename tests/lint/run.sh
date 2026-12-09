#!/bin/sh
# Tests of luna's error codes and `luna lint` (internals/specs/luna-lint.md):
# tests/lint/*_test.lua with `luna test`, an empty environment and a cache
# of its own; 180 s a file, as each starts LuaLS several times.
# Usage: xmake smoke lint   (or sh tests/lint/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
# (LuaLS is several times slower on Windows and on the Intel macOS runner: a file of tests gets three times the time there)
timeout=180
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*|Darwin) timeout=$((180 * 3)) ;; esac
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/lint)"
[ -n "$targets" ] || { echo "no lint test asked for"; exit 0; }

if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" "$luna" test --timeout "$timeout" $targets; then
    echo; echo "all lint tests passed"
else
    echo; echo "lint test(s) failed"; exit 1
fi
