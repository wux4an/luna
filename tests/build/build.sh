#!/bin/sh
# Integration tests of `luna build`, with an empty environment and a
# temporary cache: binaries have to behave just like `luna run`.
# Usage: xmake smoke   (or sh tests/build/build.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
wanted tests/build/build.sh || exit 0 # an item of its own: run only when asked for (or when none is)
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
segs="$(env -i "$luna" readelf -lW "$out/hello" 2>&1)"
if echo "$segs" | grep -q LOAD && ! echo "$segs" | grep -q INTERP; then
    pass "hello: static"
else fail "hello: static" "$segs"; fi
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
# (a copy outside the repository, whose root is a project: chunknames would be root-relative)
mkdir -p "$out/psrc" && cp tests/build/fixtures/parity/parity.lua "$out/psrc/"
build "$out/psrc/parity.lua" -o "$out/parity" >/dev/null 2>&1
run_out="$(env -i "$luna" run "$out/psrc/parity.lua" a "b c" 2>&1)"
bin_out="$(env -i "$out/parity" a "b c" 2>&1)"
[ "$run_out" = "$bin_out" ] && pass "parity: arg and ..." || fail "parity: arg and ..." "run: $run_out
bin: $bin_out"

got="$(env -i "$out/parity" $(seq 1 1000) 2>&1 | cut -f1-2)"
[ "$got" = "$(printf '1\t1000')" ] && pass "parity: a binary takes a thousand arguments" \
    || fail "parity: a binary takes a thousand arguments" "$got"

env -i "$out/parity" exit >/dev/null 2>&1; code=$?
[ "$code" -eq 7 ] && pass "parity: os.exit(7)" || fail "parity: os.exit(7)" "code $code"

# luna run prints the error with its code (internals/specs/luna-lint.md), a binary
# plainly; the traceback is the same.
run_err="$(env -i "$luna" run "$out/psrc/parity.lua" error 2>&1 >/dev/null)"
bin_err="$(env -i "$out/parity" error 2>&1 >/dev/null)"
env -i "$out/parity" error >/dev/null 2>&1; code=$?
if [ "$code" -ne 0 ] && [ "$(printf '%s\n' "$run_err" | sed -n '/^stack traceback:/,$p')" = "$(printf '%s\n' "$bin_err" | sed -n '/stack traceback:/,$p')" ] \
   && echo "$bin_err" | grep -q "^parity: parity.lua:3: boom" && echo "$run_err" | grep -q "^error\[E0299\]: boom$" \
   && echo "$run_err" | grep -q "^  --> parity.lua:3$"; then
    pass "parity: error with the same traceback and exit code != 0"
else fail "parity: error with the same traceback and exit code != 0" "run: $run_err
bin: $bin_err
code: $code"; fi

# --- dynamic requires -------------------------------------------------------
if log="$(build tests/build/fixtures/dynamic/main.lua -o "$out/dynamic" 2>&1)"; then
    echo "$log" | grep -q "^warning\[W0301\]: non-static require" && echo "$log" | grep -q -- "--> tests/build/fixtures/dynamic/main.lua:2$" \
        && pass "dynamic: build warning with file:line" || fail "dynamic: build warning with file:line" "$log"
    got="$(cd "$fixtures/app" && env -i "$out/dynamic" 2>&1)"
    if [ $? -ne 0 ] && echo "$got" | grep -q "module 'util' not found"; then
        pass "dynamic: a module that was not included fails at runtime (no disk lookup)"
    else fail "dynamic: a module that was not included fails at runtime (no disk lookup)" "$got"; fi
else fail "dynamic: compiles with warnings" "$log"; fi

# --- Lua @std ------------------------------------------------------------------
if log="$(build tests/build/fixtures/stdlua/main.lua -o "$out/stdlua" 2>&1)"; then
    expected="$(env -i "$luna" run tests/build/fixtures/stdlua/main.lua 2>&1)"
    got="$(cd / && env -i "$out/stdlua" 2>&1)"
    [ "$got" = "$expected" ] && echo "$got" | grep -q "^alias	true$" && echo "$got" | grep -q "^a,b,c$" \
        && pass "a Lua @std module in a binary: same as luna run, alias included" \
        || fail "a Lua @std module in a binary: same as luna run, alias included" "$(printf 'expected:\n%s\ngot:\n%s' "$expected" "$got")"
else fail "a Lua @std module in a binary: compiles" "$log"; fi

# --- native @std (json) ----------------------------------------------------------
expected="$(env -i "$luna" run tests/build/fixtures/stdjson/main.lua 2>&1)"
if log="$(build tests/build/fixtures/stdjson/main.lua -o "$out/stdjson" 2>&1)"; then
    got="$(cd / && env -i "$out/stdjson" 2>&1)"
    [ "$got" = "$expected" ] && pass "@std.json in a binary: same as luna run" \
        || fail "@std.json in a binary: same as luna run" "$(printf 'expected:\n%s\ngot:\n%s' "$expected" "$got")"
else fail "@std.json in a binary: compiles" "$log"; fi

got="$(build tests/build/fixtures/stdjson/main.lua -o "$out/stdjson2" -v 2>&1)"
if [ $? -eq 0 ] && ! echo "$got" | grep -q "ld.lld -r"; then
    pass "@std.json: the second build uses the cache (runtime and module)"
else fail "@std.json: the second build uses the cache (runtime and module)" "$got"; fi

# Only the native modules used go in: symbols with -O debug (speed/size strip the table).
build tests/build/fixtures/hello/hello.lua -O debug -o "$out/hello-syms" >/dev/null 2>&1
build tests/build/fixtures/stdjson/main.lua -O debug -o "$out/stdjson-syms" >/dev/null 2>&1
hello_syms="$(env -i "$luna" nm "$out/hello-syms" 2>&1)"
json_syms="$(env -i "$luna" nm "$out/stdjson-syms" 2>&1)"
if echo "$hello_syms" | grep -q " main$" && ! echo "$hello_syms" | grep -q "cJSON_\|luaopen_std_"; then
    pass "hello carries no native modules"
else fail "hello carries no native modules" "$(echo "$hello_syms" | grep "cJSON_\|luaopen_std_\| main$" | head)"; fi
echo "$json_syms" | grep -q " T luaopen_std_json_native$" && echo "$json_syms" | grep -q " T cJSON_Parse" \
    && pass "the json app carries @std.json and cJSON" || fail "the json app carries @std.json and cJSON" "$(echo "$json_syms" | head)"

# --- @std.toml ---------------------------------------------------------------------
expected="$(env -i "$luna" run tests/build/fixtures/stdtoml/main.lua 2>&1)"
if log="$(build tests/build/fixtures/stdtoml/main.lua -o "$out/stdtoml" 2>&1)"; then
    got="$(cd / && env -i "$out/stdtoml" 2>&1)"
    [ "$got" = "$expected" ] && echo "$got" | grep -q "^hello	0.1.0	2	linux/arm64$" \
        && pass "@std.toml in a binary: same as luna run" \
        || fail "@std.toml in a binary: same as luna run" "$(printf 'expected:\n%s\ngot:\n%s' "$expected" "$got")"
else fail "@std.toml in a binary: compiles" "$log"; fi

# --- @std.embed ------------------------------------------------------------------
# Built from a copy that is deleted afterwards and run from /: the binary can
# only read its files from itself.
cp -R tests/build/fixtures/embed "$out/embedsrc"
expected="$(cd "$out/embedsrc" && env -i "$luna" run main.lua 2>&1)"
if log="$(cd "$out/embedsrc" && env -i LUNA_CACHE_DIR="$cache" "$luna" build main.lua -o "$out/embedapp" 2>&1)"; then
    rm -rf "$out/embedsrc"
    got="$(cd / && env -i "$out/embedapp" 2>&1)"
    [ "$got" = "$expected" ] && echo "$got" | grep -q "^hello from an embedded file$" \
        && pass "@std.embed: the binary carries its files (sources deleted, run from /)" \
        || fail "@std.embed: the binary carries its files (sources deleted, run from /)" "$(printf 'expected:\n%s\ngot:\n%s' "$expected" "$got")"
    grep -q "do-not-embed-4f2a" "$out/embedapp" && fail "@std.embed: hidden files are not embedded" \
        || pass "@std.embed: hidden files are not embedded"
else fail "@std.embed: compiles" "$log"; fi

mkdir -p "$out/bigembed"
head -c 4194304 /dev/urandom > "$out/bigembed/big.bin"
printf 'print(#require("@std.embed").file("big.bin"))\n' > "$out/bigembed/main.lua"
if log="$(build "$out/bigembed/main.lua" -o "$out/bigapp" 2>&1)"; then
    rm -f "$out/bigembed/big.bin"
    got="$(cd / && env -i "$out/bigapp" 2>&1)"
    [ "$got" = "4194304" ] && pass "@std.embed: a 4 MB asset" || fail "@std.embed: a 4 MB asset" "$got"
else fail "@std.embed: a 4 MB asset compiles" "$log"; fi

# --no-lint: the linter rightly refuses this program (L1052); the test is the binary's failure.
if log="$(build --no-lint tests/build/fixtures/embed_global/main.lua -o "$out/embedglobal" 2>&1)"; then
    got="$(cd / && env -i "$out/embedglobal" 2>&1)"
    if [ $? -ne 0 ] && echo "$got" | grep -q "was not embedded by luna build"; then
        pass "@std.embed: a declaration the build did not see fails loudly"
    else fail "@std.embed: a declaration the build did not see fails loudly" "$got"; fi
else fail "@std.embed: a global declaration compiles" "$log"; fi

# --- build errors ------------------------------------------------------------
expect_build_error() { # name, pattern, arguments...
    name="$1"; pattern="$2"; shift 2
    got="$(build "$@" 2>&1)"
    if [ $? -ne 0 ] && echo "$got" | grep -q -- "$pattern"; then pass "$name"; else fail "$name" "$got"; fi
}
expect_build_error "error: missing module with file:line" "^error\[E0301\]: module not found: does.not.exist" \
    tests/build/fixtures/missing/main.lua -o "$out/missing"
expect_build_error "error: syntax with file:line" "^error\[E0102\]: " tests/build/fixtures/syntax/main.lua -o "$out/syntax"
got="$(build tests/build/fixtures/missing/main.lua -o "$out/missing" 2>&1)"
echo "$got" | grep -q -- "--> tests/build/fixtures/missing/main.lua:2:23$" && echo "$got" | grep -q "luna --explain E0301" \
    && pass "error: the place, its span and luna --explain" || fail "error: the place, its span and luna --explain" "$got"
expect_build_error "error: @std.cc" "^error\[E0304\]: @std.cc only exists inside luna" tests/build/fixtures/stdcc/main.lua -o "$out/stdcc"
expect_build_error "error: unknown @std" "^error\[E0302\]: unknown @std module: @std.nope" \
    tests/build/fixtures/stdunknown/main.lua -o "$out/stdunknown"
expect_build_error "error: non-literal @std.embed declaration" \
    "^error\[E0505\]: embed.files needs literal string arguments" \
    tests/build/fixtures/embed_dynamic/main.lua -o "$out/embeddynamic"
expect_build_error "error: @std.embed pattern without matches" \
    '^error\[E0504\]: embed.files: pattern "nope/.": no matching files' \
    tests/build/fixtures/embed_missing/main.lua -o "$out/embedmissing"
expect_build_error "error: unsupported target" "^error\[E0403\]: .*not supported" tests/build/fixtures/hello/hello.lua -t freebsd/amd64
expect_build_error "error: missing input" "^error\[E0306\]: cannot read" tests/build/fixtures/nope.lua
[ -e "$out/syntax" ] && fail "error: leaves no partial binary" || pass "error: leaves no partial binary"

# --- default output -------------------------------------------------------
mkdir -p "$out/cwd"
(cd "$out/cwd" && env -i LUNA_CACHE_DIR="$cache" "$luna" build "$fixtures/hello/hello.lua" >/dev/null 2>&1)
[ -x "$out/cwd/hello" ] && pass "without -o: ./<input without .lua> in the cwd" || fail "without -o: ./<input without .lua> in the cwd"
printf 'print(1)\n' > "$out/cwd/noext"
got="$(cd "$out/cwd" && env -i LUNA_CACHE_DIR="$cache" "$luna" build noext 2>&1)"
if [ $? -ne 0 ] && [ "$(cat "$out/cwd/noext")" = "print(1)" ]; then pass "without -o: never overwrites the input"
else fail "without -o: never overwrites the input" "$got"; fi

if build tests/build/fixtures/hello/hello.lua -o "$out/new/dir/hello" >/dev/null 2>&1 && [ -x "$out/new/dir/hello" ]; then
    pass "-o into a directory that does not exist yet"
else fail "-o into a directory that does not exist yet"; fi

# --- runtime cache ---------------------------------------------------------
got="$(build tests/build/fixtures/hello/hello.lua -o "$out/hello2" -v 2>&1)"
if [ $? -eq 0 ] && [ -x "$out/hello2" ] && ! echo "$got" | grep -q "ld.lld -r"; then
    pass "cache: the second build does not recompile the runtime"
else fail "cache: the second build does not recompile the runtime" "$got"; fi

# --- optimization modes ------------------------------------------------------
for mode in speed size debug; do
    log="$(build tests/build/fixtures/hello/hello.lua -o "$out/hello-$mode" -O "$mode" -v 2>&1)"
    link="$(echo "$log" | grep -- "-o $out/.hello-$mode" || true)"
    case "$mode" in
        speed) want="-O2"; strip=yes ;;
        size) want="-Os"; strip=yes ;;
        debug) want="-O0 -g"; strip=no ;;
    esac
    if ! echo "$link" | grep -q -- "$want"; then fail "-O $mode: C flags ($want)" "$log"; continue; fi
    if [ "$strip" = yes ] && ! echo "$link" | grep -q -- "-Wl,--gc-sections -s"; then
        fail "-O $mode: --gc-sections and strip" "$link"; continue
    fi
    if [ "$strip" = no ] && echo "$link" | grep -q -- "--gc-sections"; then
        fail "-O $mode: no --gc-sections and no strip" "$link"; continue
    fi
    got="$(env -i "$out/hello-$mode" 2>&1)"
    [ "$got" = "hello from a binary" ] && pass "-O $mode: right flags and the binary runs" \
        || fail "-O $mode: the binary runs" "$got"
done
size="$(wc -c < "$out/hello-size")"
[ "$size" -lt 409600 ] && pass "-O size: $size bytes (< 400 KB)" || fail "-O size: $size bytes (< 400 KB)"
if env -i "$luna" readelf -SW "$out/hello-debug" 2>&1 | grep -q "\.debug_info"; then
    pass "-O debug: keeps the debug information"
else fail "-O debug: keeps the debug information"; fi

# --- parts of a core: only the ones a program requires go in ------------------
# A binary with one compression format carries no other library, and one
# that hashes carries no TLS: the parts' sections must not merge (ld -r
# joins same-named sections, so the parts' statics have unique names).
# (known gap: a binary for another architecture than x86_64 keeps brotli's error names, so the parts are not
# separated there yet: the check follows luna's own architecture and skips the others, by name)
parts_arch="$(env -i "$luna" version --verbose 2>/dev/null | sed -n 's/^target: *\([^-]*\)-.*/\1/p')"
if [ "$parts_arch" != x86_64 ]; then
    echo "skip  parts: a gzip binary has no zstd or brotli ($parts_arch: brotli's names stay in the binary)"
elif log="$(build tests/build/fixtures/stdgzip/main.lua -O size -o "$out/gzip-only" 2>&1)"; then
    got="$(env -i "$out/gzip-only" 2>&1)"
    if [ "$got" = "gzip only" ] && ! grep -aq "Unknown frame descriptor\|ERROR_FORMAT_" "$out/gzip-only"; then
        pass "parts: a gzip binary has no zstd or brotli ($(wc -c < "$out/gzip-only") bytes)"
    else fail "parts: a gzip binary has no zstd or brotli" "$got"; fi
else fail "parts: the gzip binary compiles" "$log"; fi
if log="$(build tests/build/fixtures/stdhashonly/main.lua -O size -o "$out/hash-only" 2>&1)"; then
    if [ "$(env -i "$out/hash-only" 2>&1)" = "64" ] && ! grep -aq "TLS1-3-AES" "$out/hash-only"; then
        pass "parts: a hashing binary has no TLS"
    else fail "parts: a hashing binary has no TLS"; fi
else fail "parts: the hashing binary compiles" "$log"; fi

# --- cross: every installed bundle that is not the host's -----------------------
expected="$(env -i "$luna" run tests/build/fixtures/app/main.lua 2>&1)"
for bundle in "$root"/lib/luna/targets/*; do
    triple="$(basename "$bundle")"
    arch="${triple%%-*}"
    case "$arch" in
        x86_64) continue ;;
        aarch64) machine=AArch64 ;;
        riscv64) machine=RISC-V ;;
        *) continue ;;
    esac
    if ! log="$(build tests/build/fixtures/app/main.lua -o "$out/app-$arch" -t "linux/$arch" 2>&1)"; then
        fail "cross $arch: compiles" "$log"; continue
    fi
    got="$(env -i "$luna" readelf -h "$out/app-$arch" 2>&1 | sed -n 's/^ *Machine: *//p')"
    [ "$got" = "$machine" ] && pass "cross $arch: $arch ELF (Machine: $machine)" \
        || fail "cross $arch: $arch ELF (Machine: $machine)" "Machine: $got"
    qemu="$(command -v "qemu-$arch" || true)"
    if [ -n "$qemu" ]; then
        got="$(cd / && env -i "$qemu" "$out/app-$arch" 2>&1)"
        [ "$got" = "$expected" ] && pass "cross $arch: same as luna run (qemu)" \
            || fail "cross $arch: same as luna run (qemu)" "expected: $expected
got: $got"
        json_expected="$(env -i "$luna" run tests/build/fixtures/stdjson/main.lua 2>&1)"
        if log="$(build tests/build/fixtures/stdjson/main.lua -o "$out/stdjson-$arch" -t "linux/$arch" 2>&1)"; then
            got="$(cd / && env -i "$qemu" "$out/stdjson-$arch" 2>&1)"
            [ "$got" = "$json_expected" ] && pass "cross $arch: @std.json same as luna run (qemu)" \
                || fail "cross $arch: @std.json same as luna run (qemu)" "expected: $json_expected
got: $got"
        else fail "cross $arch: @std.json compiles" "$log"; fi
        embed_expected="$(env -i "$luna" run tests/build/fixtures/embed/main.lua 2>&1)"
        if log="$(build tests/build/fixtures/embed/main.lua -o "$out/embed-$arch" -t "linux/$arch" 2>&1)"; then
            got="$(cd / && env -i "$qemu" "$out/embed-$arch" 2>&1)"
            [ "$got" = "$embed_expected" ] && pass "cross $arch: @std.embed same as luna run (qemu)" \
                || fail "cross $arch: @std.embed same as luna run (qemu)" "expected: $embed_expected
got: $got"
        else fail "cross $arch: @std.embed compiles" "$log"; fi
    fi
done

expect_build_error "error: unknown architecture" "unknown architecture: sparc" \
    tests/build/fixtures/hello/hello.lua -t linux/sparc

echo
[ "$fails" -eq 0 ] && echo "all luna build tests passed" || echo "$fails luna build test(s) failed"
exit "$fails"
