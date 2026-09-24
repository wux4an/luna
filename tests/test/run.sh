#!/bin/sh
# Tests of `luna test`, with an empty environment.
# Usage: xmake smoke   (or sh tests/test/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"
f=tests/test/fixtures
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }
# check <name> <expected exit code> <text that must appear> -- <luna test args>
check() {
    name="$1"; want="$2"; text="$3"; shift 4
    got="$(env -i "$luna" test "$@" 2>&1)"; code=$?
    if [ "$code" -eq "$want" ] && echo "$got" | grep -qF -- "$text"; then pass "$name"
    else fail "$name" "$(printf 'code %s (expected %s)\n%s' "$code" "$want" "$got")"; fi
}

check "directory: discovers by pattern, recursively, with lib/" 0 \
    "3 test(s) in 2 file(s): 3 passed, 0 failed" -- "$f/pass"
got="$(env -i "$luna" test "$f/pass" 2>&1)"
if echo "$got" | grep -q "hidden\|helper\|should not run"; then
    fail "directory: skips hidden directories and files that are not tests" "$got"
else pass "directory: skips hidden directories and files that are not tests"; fi
echo "$got" | grep -q "^hello from the test$" && pass "the test's own output is kept" \
    || fail "the test's own output is kept" "$got"
echo "$got" | grep -q "^$f/pass/a_test.lua$" && echo "$got" | grep -q "^  ✓ module from lib/$" \
    && pass "each file with its results" || fail "each file with its results" "$got"

got="$(cd "$f/pass" && env -i "$luna" test 2>&1)"
echo "$got" | grep -qF "3 test(s) in 2 file(s)" && pass "without arguments: searches ." \
    || fail "without arguments: searches ." "$got"

check "explicit file without the pattern; a failure gives exit code 1" 1 \
    "2 test(s) in 1 file(s): 1 passed, 1 failed" -- "$f/fail.lua"
check "--filter: only the matching tests run" 0 \
    "1 test(s) in 1 file(s): 1 passed, 0 failed" -- "$f/fail.lua" --filter "^pa"
check "--filter without matches" 0 "0 test(s) in 1 file(s)" -- --filter "nothing" "$f/fail.lua"

check "syntax error: the file fails" 1 "1 failed" -- "$f/crash_syntax.lua"
check "os.exit in the test: the file fails" 1 "exited without reporting" -- "$f/crash_exit.lua"
check "file-level error: fails, and what ran before counts" 1 \
    "2 test(s) in 1 file(s): 1 passed, 1 failed" -- "$f/crash_toplevel.lua"
check "several files: they add up" 1 \
    "7 test(s) in 4 file(s): 5 passed, 2 failed" -- "$f/pass" "$f/fail.lua" "$f/crash_toplevel.lua"

check "no tests: exit code 0" 0 "no tests found" -- "$f/pass/lib"
check "missing path: error" 1 "does not exist: $f/nothing" -- "$f/nothing"
check "unknown option: error and usage" 1 "Usage: luna test" -- --nope
check "--help" 0 "Usage: luna test" -- --help

echo
[ "$fails" -eq 0 ] && echo "all luna test tests passed" || echo "$fails luna test test(s) failed"
exit "$fails"
