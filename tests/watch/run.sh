#!/bin/sh
# Tests of luna run --watch and luna test --watch (tests/watch/*_test.lua),
# with `luna test` (a missing restart fails by its own deadline, a hang by
# the timeout) and an empty environment.
# Usage: xmake smoke   (or sh tests/watch/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

if env -i LUNA="$luna" "$luna" test tests/watch; then
    echo; echo "all watch tests passed"
else
    echo; echo "watch test(s) failed"; exit 1
fi
