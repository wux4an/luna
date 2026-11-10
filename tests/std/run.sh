#!/bin/sh
# Tests of the @std modules (tests/std/*_test.lua), with `luna test` and an
# empty environment, then the same files as built binaries (binaries.sh).
# Usage: sh tests/std/run.sh [module...]   (tests/run.lua runs it)
#   module   only the tests of @std.<module> (<module>_test.lua, <module>_*_test.lua)
#   LUNA=<path> tests another luna; LUNA_TEST_TARGETS chooses the binaries' targets.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

files=""
for module in "$@"; do
    found="$(ls tests/std/"$module"_test.lua tests/std/"$module"_*_test.lua 2>/dev/null)"
    [ -n "$found" ] || { echo "tests/std/run.sh: no tests for @std.$module"; exit 2; }
    files="$files $found"
done

# shellcheck disable=SC2086 # the file list is split on purpose
if env -i "$luna" test ${files:-tests/std}; then
    echo; echo "all @std tests passed"
else
    echo; echo "@std test(s) failed"; exit 1
fi
echo
LUNA="$luna" sh tests/std/binaries.sh "$@"
