#!/bin/sh
# Tests of `luna lsp` (internals/specs/luna-lsp.md): tests/lsp/*_test.lua with
# `luna test`, an empty environment and a client of our own
# (lib/client.lua); each server has a cache of its own. 300 s a file, as
# each starts LuaLS several times.
# Usage: xmake smoke lsp   (or sh tests/lsp/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"
# (LuaLS is several times slower on Windows and on the Intel macOS runner: a file of tests gets three times the time there)
timeout=300
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*|Darwin) timeout=$((300 * 3)) ;; esac
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/lsp)"
[ -n "$targets" ] || { echo "no lsp test asked for"; exit 0; }

if env -i LUNA="$luna" "$luna" test --timeout "$timeout" $targets; then
    echo; echo "all lsp tests passed"
else
    echo; echo "lsp test(s) failed"; exit 1
fi
