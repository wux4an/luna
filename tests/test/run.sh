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
echo "$got" | grep -q "^$f/pass/a_test.lua ([0-9.]* s)$" && echo "$got" | grep -q "^  ✓ module from lib/$" \
    && pass "each file with its results and its time" || fail "each file with its results and its time" "$got"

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

# --- robust runs (docs/specs/test-robust.md) ---------------------------------------
got="$(env -i "$luna" test "$f/pass" "$f/fail.lua" "$f/crash_toplevel.lua" 2>&1)"
summary="$(echo "$got" | sed -n '/^failures:$/,$p')"
if echo "$summary" | grep -q "^  $f/fail.lua › fails$" && echo "$summary" | grep -q "^      fail.lua:4: expected 2, got 1$" &&
   echo "$summary" | grep -q "^  $f/crash_toplevel.lua$" &&
   echo "$summary" | grep -q "^7 test(s) in 4 file(s): 5 passed, 2 failed ([0-9.]* s)$"; then
    pass "summary: every failure again with file, name and message, then totals and time"
else fail "summary: every failure again with file, name and message, then totals and time" "$got"; fi

strip_times() { sed 's/([0-9.]* s)//'; }
# slow_fail.lua comes first and ends last: blocks and the failure summary
# must still follow the order of the arguments.
one="$(env -i "$luna" test -j 1 "$f/slow_fail.lua" "$f/pass" "$f/fail.lua" "$f/crash_exit.lua" 2>&1 | strip_times)"
four="$(env -i "$luna" test -j 4 "$f/slow_fail.lua" "$f/pass" "$f/fail.lua" "$f/crash_exit.lua" 2>&1 | strip_times)"
[ "$one" = "$four" ] && pass "-j: the output does not depend on it" || fail "-j: the output does not depend on it"     "$(printf -- '-j 1:
%s
-j 4:
%s' "$one" "$four")"

ctl="$(mktemp -d)"
got="$(env -i "$luna" run "$f/ctrl_c.lua" "$luna" "$f/hang_pid.lua" "$ctl/hang.pid" 2>&1)"
[ "$got" = "$(printf 'INT\tgone')" ] && pass "Ctrl-C: luna test and the running test files end" \
    || fail "Ctrl-C: luna test and the running test files end" "$got"
rm -rf "$ctl"

start=$(date +%s)
got="$(env -i "$luna" test --timeout 1 "$f/hang.lua" "$f/pass" 2>&1)"; code=$?
elapsed=$(( $(date +%s) - start ))
if [ $code -ne 0 ] && [ $elapsed -lt 10 ] && echo "$got" | grep -q "timed out after 1 s" &&
   echo "$got" | grep -q "4 test(s) in 3 file(s): 3 passed, 1 failed"; then
    pass "--timeout: a stuck file is killed and counts as a failure"
else fail "--timeout: a stuck file is killed and counts as a failure" "$(printf 'code %s, %s s
%s' "$code" "$elapsed" "$got")"; fi
check "--timeout 1 kills a slow file" 1 "timed out after 1 s" -- --timeout 1 "$f/slow.lua"
check "--timeout 0 disables the timeout" 0 "1 test(s) in 1 file(s): 1 passed, 0 failed" -- --timeout 0 "$f/slow.lua"
check "-j must be a whole number" 1 "-j: must be a whole number" -- -j x "$f/pass"

proj="$(mktemp -d)"
(cd "$proj" && env -i "$luna" init app >/dev/null 2>&1)
got="$(cd "$proj/app/src" && env -i "$luna" test 2>&1)"
echo "$got" | grep -q "^../tests/greet_test.lua (" && echo "$got" | grep -qF "1 test(s) in 1 file(s): 1 passed, 0 failed" \
    && pass "project mode: [test] paths from any subdirectory" || fail "project mode: [test] paths from any subdirectory" "$got"
printf '\n[test]\ntimeout = 1\n' >> "$proj/app/Luna.toml"
cp "$f/slow.lua" "$proj/app/tests/slow_test.lua"
got="$(cd "$proj/app" && env -i "$luna" test 2>&1)"
echo "$got" | grep -q "timed out after 1 s" && pass "project mode: [test] timeout" \
    || fail "project mode: [test] timeout" "$got"
rm -rf "$proj"
check "missing path: error" 1 "does not exist: $f/nothing" -- "$f/nothing"
check "unknown option: error and usage" 1 "Usage: luna test" -- --nope
check "--help" 0 "Usage: luna test" -- --help

echo
[ "$fails" -eq 0 ] && echo "all luna test tests passed" || echo "$fails luna test test(s) failed"
exit "$fails"
