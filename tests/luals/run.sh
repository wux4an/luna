#!/bin/sh
# Tests of LuaLS as luna builds and installs it (docs/specs/luals.md):
# tests/luals/*_test.lua with `luna test` and an empty environment.
# Usage: xmake smoke luals   (or sh tests/luals/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

if env -i LUNA="$luna" "$luna" test tests/luals; then
    echo; echo "all luals tests passed"
else
    echo; echo "luals test(s) failed"; exit 1
fi
