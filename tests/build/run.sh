#!/bin/sh
# Tests of `luna build`: unit tests in Lua (tests/build/unit/*_test.lua,
# run with `luna run`), with an empty environment.
# Usage: xmake smoke   (or sh tests/build/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"
fails=0

for test in tests/build/unit/*_test.lua; do
    if log="$(env -i "$luna" run "$test" 2>&1)"; then
        echo "ok    $test"
    else
        echo "FAIL  $test"; echo "$log" | sed 's/^/      /'
        fails=$((fails + 1))
    fi
done

echo
[ "$fails" -eq 0 ] && echo "all build tests passed" || echo "$fails build test(s) failed"
exit "$fails"
