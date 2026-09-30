#!/bin/sh
# Tests of the @std modules (tests/std/*_test.lua), with `luna test` and an
# empty environment, then the same files as built binaries (binaries.sh).
# Usage: xmake smoke   (or sh tests/std/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

if env -i "$luna" test tests/std; then
    echo; echo "all @std tests passed"
else
    echo; echo "@std test(s) failed"; exit 1
fi
echo
LUNA="$luna" sh tests/std/binaries.sh
