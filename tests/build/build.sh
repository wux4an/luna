#!/bin/sh
# Integration tests of `luna build`, with an empty environment and a
# temporary cache: binaries have to behave just like `luna run`.
# Usage: xmake smoke   (or sh tests/build/build.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
fixtures="$root/tests/build/fixtures"
out="$(mktemp -d)"
cache="$out/cache"
trap 'rm -rf "$out"' EXIT
cd "$root"
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }
build() { env -i LUNA_CACHE_DIR="$cache" "$luna" build "$@"; }

# --- hello world -----------------------------------------------------------
if log="$(build tests/build/fixtures/hello/hello.lua -o "$out/hello" 2>&1)"; then
    pass "hello: compiles"
else fail "hello: compiles" "$log"; fi
got="$(env -i "$out/hello" 2>&1)"
[ "$got" = "hello from a binary" ] && pass "hello: runs in an empty environment" || fail "hello: runs in an empty environment" "$got"
if [ -f "$out/hello" ] && ! readelf -lW "$out/hello" 2>/dev/null | grep -q INTERP; then
    pass "hello: static"
else fail "hello: static"; fi
size="$(wc -c < "$out/hello" 2>/dev/null || echo 999999999)"
[ "$size" -lt 409600 ] && pass "hello: $size bytes (< 400 KB)" || fail "hello: $size bytes (< 400 KB)"

# --- modules: same output as luna run, from another directory ------------
expected="$(env -i "$luna" run tests/build/fixtures/app/main.lua 2>&1)"
if log="$(build tests/build/fixtures/app/main.lua -o "$out/app" 2>&1)"; then
    got="$(cd / && env -i "$out/app" 2>&1)"
    [ "$got" = "$expected" ] && pass "app: modules from the directory, from lib/ and with a cycle, same as luna run" \
        || fail "app: modules from the directory, from lib/ and with a cycle, same as luna run" "expected: $expected
got: $got"
else fail "app: compiles" "$log"; fi

# --- arg, ..., os.exit and errors identical to luna run ------------------
build tests/build/fixtures/parity/parity.lua -o "$out/parity" >/dev/null 2>&1
run_out="$(env -i "$luna" run tests/build/fixtures/parity/parity.lua a "b c" 2>&1)"
bin_out="$(env -i "$out/parity" a "b c" 2>&1)"
[ "$run_out" = "$bin_out" ] && pass "parity: arg and ..." || fail "parity: arg and ..." "run: $run_out
bin: $bin_out"

env -i "$out/parity" exit >/dev/null 2>&1; code=$?
[ "$code" -eq 7 ] && pass "parity: os.exit(7)" || fail "parity: os.exit(7)" "code $code"

run_err="$(env -i "$luna" run tests/build/fixtures/parity/parity.lua error 2>&1 >/dev/null | sed 's/^luna: //')"
bin_err="$(env -i "$out/parity" error 2>&1 >/dev/null | sed 's/^parity: //')"
env -i "$out/parity" error >/dev/null 2>&1; code=$?
if [ "$code" -ne 0 ] && [ "$run_err" = "$bin_err" ] && echo "$bin_err" | grep -q "parity.lua:3: boom"; then
    pass "parity: error with the same traceback and exit code != 0"
else fail "parity: error with the same traceback and exit code != 0" "run: $run_err
bin: $bin_err
code: $code"; fi

# --- dynamic requires -------------------------------------------------------
if log="$(build tests/build/fixtures/dynamic/main.lua -o "$out/dynamic" 2>&1)"; then
    echo "$log" | grep -q "dynamic/main.lua:2: non-static require" \
        && pass "dynamic: build warning with file:line" || fail "dynamic: build warning with file:line" "$log"
    got="$(cd "$fixtures/app" && env -i "$out/dynamic" 2>&1)"
    if [ $? -ne 0 ] && echo "$got" | grep -q "module 'util' not found"; then
        pass "dynamic: a module that was not included fails at runtime (no disk lookup)"
    else fail "dynamic: a module that was not included fails at runtime (no disk lookup)" "$got"; fi
else fail "dynamic: compiles with warnings" "$log"; fi

# --- build errors ------------------------------------------------------------
expect_build_error() { # name, pattern, arguments...
    name="$1"; pattern="$2"; shift 2
    got="$(build "$@" 2>&1)"
    if [ $? -ne 0 ] && echo "$got" | grep -q -- "$pattern"; then pass "$name"; else fail "$name" "$got"; fi
}
expect_build_error "error: missing module with file:line" "missing/main.lua:2: module not found" \
    tests/build/fixtures/missing/main.lua -o "$out/missing"
expect_build_error "error: syntax with file:line" "syntax/main.lua:2:" tests/build/fixtures/syntax/main.lua -o "$out/syntax"
expect_build_error "error: @std.cc" "@std.cc only exists inside luna" tests/build/fixtures/stdcc/main.lua -o "$out/stdcc"
expect_build_error "error: unsupported target" "not supported" tests/build/fixtures/hello/hello.lua -t windows/amd64
expect_build_error "error: missing input" "cannot read" tests/build/fixtures/nope.lua
[ -e "$out/syntax" ] && fail "error: leaves no partial binary" || pass "error: leaves no partial binary"

# --- default output -------------------------------------------------------
mkdir -p "$out/cwd"
(cd "$out/cwd" && env -i LUNA_CACHE_DIR="$cache" "$luna" build "$fixtures/hello/hello.lua" >/dev/null 2>&1)
[ -x "$out/cwd/hello" ] && pass "without -o: ./<input without .lua> in the cwd" || fail "without -o: ./<input without .lua> in the cwd"
printf 'print(1)\n' > "$out/cwd/noext"
got="$(cd "$out/cwd" && env -i LUNA_CACHE_DIR="$cache" "$luna" build noext 2>&1)"
if [ $? -ne 0 ] && [ "$(cat "$out/cwd/noext")" = "print(1)" ]; then pass "without -o: never overwrites the input"
else fail "without -o: never overwrites the input" "$got"; fi

# --- runtime cache ---------------------------------------------------------
got="$(build tests/build/fixtures/hello/hello.lua -o "$out/hello2" -v 2>&1)"
if [ $? -eq 0 ] && [ -x "$out/hello2" ] && ! echo "$got" | grep -q "ld.lld -r"; then
    pass "cache: the second build does not recompile the runtime"
else fail "cache: the second build does not recompile the runtime" "$got"; fi

echo
[ "$fails" -eq 0 ] && echo "all luna build tests passed" || echo "$fails luna build test(s) failed"
exit "$fails"
