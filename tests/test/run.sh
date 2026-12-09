#!/bin/sh
# Tests of `luna test`, with an empty environment.
# Usage: xmake smoke   (or sh tests/test/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
cd "$root"
# A copy outside the repository: its root is a project, and `luna test` in a
# fixture directory would run the repository's tests.
fx="$(physical_dir "$(mktemp -d)")"
trap 'rm -rf "$fx"' EXIT
cp -r tests/test/fixtures "$fx/fixtures"
f="$fx/fixtures"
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
check "os.exit in the test: the file fails" 1 "[E0804] exited without reporting" -- "$f/crash_exit.lua"
check "file-level error: fails, and what ran before counts" 1 \
    "2 test(s) in 1 file(s): 1 passed, 1 failed" -- "$f/crash_toplevel.lua"
check "several files: they add up" 1 \
    "7 test(s) in 4 file(s): 5 passed, 2 failed" -- "$f/pass" "$f/fail.lua" "$f/crash_toplevel.lua"

check "no tests: exit code 0" 0 "no tests found" -- "$f/pass/lib"

# --- robust runs (internals/specs/test-robust.md) ---------------------------------------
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

case "$(uname -s)" in
MINGW*|MSYS*|CYGWIN*)
    echo "skip  Ctrl-C: luna test and the running test files end (Windows has no signals to a process group: Ctrl-C reaches a console, not a pid)" ;;
*)
    ctl="$(physical_dir "$(mktemp -d)")"
    got="$(env -i "$luna" run "$f/ctrl_c.lua" "$luna" "$f/hang_pid.lua" "$ctl/hang.pid" 2>&1)"
    [ "$got" = "$(printf 'INT\tgone')" ] && pass "Ctrl-C: luna test and the running test files end" \
        || fail "Ctrl-C: luna test and the running test files end" "$got"
    rm -rf "$ctl" ;;
esac

# The limit is shared by every file of the run, so the files that must pass need room: on a machine that runs
# luna emulated (rv64 under qemu) merely starting a test file took more than the 1 s this used to be, and the
# files that pass failed too (a flake of the release run). `limit` is 1 s when running the passing files takes
# less than a second, else it grows with how long they take; the hung file is still killed by it, and the
# files that pass still must not be.
start=$(date +%s)
env -i "$luna" test --timeout 0 "$f/pass" >/dev/null 2>&1
limit=$(( 1 + 4 * ($(date +%s) - start) ))
start=$(date +%s)
got="$(env -i "$luna" test --timeout "$limit" "$f/hang.lua" "$f/pass" 2>&1)"; code=$?
elapsed=$(( $(date +%s) - start ))
if [ $code -ne 0 ] && [ $elapsed -lt $(( 10 + 2 * limit )) ] && echo "$got" | grep -q "timed out after $limit s" &&
   echo "$got" | grep -q "4 test(s) in 3 file(s): 3 passed, 1 failed"; then
    pass "--timeout: a stuck file is killed and counts as a failure"
else fail "--timeout: a stuck file is killed and counts as a failure" "$(printf 'code %s, %s s
%s' "$code" "$elapsed" "$got")"; fi
check "--timeout 1 kills a slow file" 1 "[E0803] timed out after 1 s" -- --timeout 1 "$f/slow.lua"
check "--timeout 0 disables the timeout" 0 "1 test(s) in 1 file(s): 1 passed, 0 failed" -- --timeout 0 "$f/slow.lua"
check "-j must be a whole number (a usage error)" 2 "-j: \"x\" is not an integer" -- -j x "$f/pass"

proj="$(physical_dir "$(mktemp -d)")"
(cd "$proj" && env -i "$luna" init app >/dev/null 2>&1)
got="$(cd "$proj/app/src" && env -i "$luna" test 2>&1)"
# The template's example is a doctest too (internals/specs/luna-doc.md).
echo "$got" | grep -q "^../tests/greet_test.lua (" && echo "$got" | grep -qF "2 test(s) in 2 file(s): 2 passed, 0 failed" \
    && pass "project mode: [test] paths from any subdirectory" || fail "project mode: [test] paths from any subdirectory" "$got"
printf '\n[test]\ntimeout = 1\n' >> "$proj/app/Luna.toml"
cp "$f/slow.lua" "$proj/app/tests/slow_test.lua"
got="$(cd "$proj/app" && env -i "$luna" test 2>&1)"
echo "$got" | grep -q "timed out after 1 s" && pass "project mode: [test] timeout" \
    || fail "project mode: [test] timeout" "$got"
rm -rf "$proj"
check "missing path: error" 1 "does not exist: $f/nothing" -- "$f/nothing"
check "unknown flag: a usage error that points to the help" 2 "Run 'luna test --help' for usage." -- --nope
check "--help" 0 "Usage: luna test" -- --help

# --- round 3 additions (internals/specs/std-test-plus.md, std-bench.md) ------------------
p="$f/plus"
check "hooks, spies, mocks, fake time; skipped and todo counted apart" 0 \
    "7 test(s) in 1 file(s): 7 passed, 0 failed, 1 skipped, 1 todo" -- "$p/hooks.lua"
got="$(env -i "$luna" test "$p/hooks.lua" 2>&1)"
echo "$got" | grep -q "^  - not now (skipped)$" && echo "$got" | grep -q "^  - later (todo)$" \
    && pass "skip and todo are listed" || fail "skip and todo are listed" "$got"
check "a failing test still runs after_each and undoes its mocks" 1 \
    "2 test(s) in 1 file(s): 1 passed, 1 failed" -- "$p/hooks_fail.lua"
check "only: the others do not run" 0 "only: 2 other test(s) not run" -- "$p/only.lua"
check "only through another name: every test runs, and it says so" 0 \
    "test.only was not found before the file ran" -- "$p/only_hidden.lua"
existing="$(env -i "$luna" test "$f/pass" 2>&1 | strip_times)"
echo "$existing" | grep -q "skipped\|todo\|only" && fail "files without the additions keep their output" "$existing" \
    || pass "files without the additions keep their output"

snap="$(physical_dir "$(mktemp -d)")"
cp "$p/snap.lua" "$snap/snap_test.lua"
check "snapshot: written the first time" 0 "1 passed, 0 failed" -- "$snap/snap_test.lua"
if [ -f "$snap/__snapshots__/snap_test.snap" ] && grep -q '^\["report"\] = ' "$snap/__snapshots__/snap_test.snap" &&
   grep -q '^\["report : named"\] = ' "$snap/__snapshots__/snap_test.snap"; then
    pass "snapshot: __snapshots__/<file>.snap, keyed by the test's name"
else fail "snapshot: __snapshots__/<file>.snap, keyed by the test's name" "$(cat "$snap/__snapshots__/snap_test.snap" 2>&1)"; fi
check "snapshot: the same value matches" 0 "1 passed, 0 failed" -- "$snap/snap_test.lua"
got="$(env -i SNAP_VALUE=4 "$luna" test "$snap/snap_test.lua" 2>&1)"; code=$?
if [ $code -eq 1 ] && echo "$got" | grep -qF 'snapshot "report" differs' && echo "$got" | grep -q "^       *-  *3,$" &&
   echo "$got" | grep -q "^       *+  *4,$"; then
    pass "snapshot: a different value fails with a diff"
else fail "snapshot: a different value fails with a diff" "$got"; fi
got="$(env -i SNAP_VALUE=4 "$luna" test --update-snapshots "$snap/snap_test.lua" 2>&1)" &&
    env -i SNAP_VALUE=4 "$luna" test "$snap/snap_test.lua" >/dev/null 2>&1 \
    && pass "--update-snapshots: rewrites it" || fail "--update-snapshots: rewrites it" "$got"
rm -rf "$snap"

got="$(env -i "$luna" test --bench "$f/bench" 2>&1)"; code=$?
if [ $code -eq 0 ] && echo "$got" | grep -q "^  concat  *[0-9.]* [nµm]*s/op  ±[0-9.]*%  [0-9 ]* ops/s$" &&
   echo "$got" | grep -Eq "^    (small|larger)  .*   fastest$" &&
   echo "$got" | grep -q "× slower$" && echo "$got" | grep -qF "3 benchmark(s) in 1 file(s), 0 failed"; then
    pass "--bench: runs the bench files, lines and comparison"
else fail "--bench: runs the bench files, lines and comparison" "$got"; fi
check "bench files are not tests" 0 "no tests found" -- "$f/bench"
check "--bench --filter" 0 "1 benchmark(s) in 1 file(s)" -- --bench --filter "small" "$f/bench"

echo
[ "$fails" -eq 0 ] && echo "all luna test tests passed" || echo "$fails luna test test(s) failed"
exit "$fails"
