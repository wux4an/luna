#!/bin/sh
# Project mode of `luna build` and `luna run`, with an empty environment
# (internals/specs/build-project.md).
# Usage: xmake smoke   (or sh tests/project/build.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cache="${LUNA_TEST_CACHE:-$root/build/tests/cache}" # shared by the tests (tests/README.md)
luna="${LUNA:-$root/luna}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }
in_dir() { dir="$1"; shift; (cd "$dir" && env -i LUNA_CACHE_DIR="$cache" "$luna" "$@"); }

(cd "$out" && env -i "$luna" init app >/dev/null 2>&1)
app="$out/app"

# --- luna build -------------------------------------------------------------------
if got="$(in_dir "$app" build 2>&1)" && [ "$("$app/dist/app")" = "Hello, world!" ]; then
    pass "build: no arguments at the root → dist/app"
else fail "build: no arguments at the root → dist/app" "$got"; fi
host_os_arch="$(echo "$got" | sed -n 's|^built dist/app (\([a-z0-9/]*\), speed) .* in .* s$|\1|p')"
[ -n "$host_os_arch" ] && echo "$got" | grep -q "^  lua: src/main.lua + 1 module$" \
    && pass "build: the report names binary, target, mode, size, time and modules" \
    || fail "build: the report names binary, target, mode, size, time and modules" "$got"

command rm -f "$app/dist/app"
got="$(in_dir "$app/src" build 2>&1)"
[ -x "$app/dist/app" ] && echo "$got" | grep -q "^built ../dist/app " \
    && pass "build: from a subdirectory, paths shown relative to it" \
    || fail "build: from a subdirectory, paths shown relative to it" "$got"

got="$(in_dir "$app" build -q 2>&1)"
[ -z "$got" ] && pass "build -q: no report" || fail "build -q: no report" "$got"

got="$(in_dir "$app" build -O size 2>&1)"
echo "$got" | grep -q "^built dist/app ($host_os_arch, size) " && pass "build: flags override Luna.toml" \
    || fail "build: flags override Luna.toml" "$got"

printf '\n[build]\noptimize = "debug"\noutput = "out/bin"\n' >> "$app/Luna.toml"
got="$(in_dir "$app" build 2>&1)"
[ -x "$app/out/bin/app" ] && echo "$got" | grep -q "^built out/bin/app ($host_os_arch, debug) " \
    && pass "build: [build] output and optimize" || fail "build: [build] output and optimize" "$got"
sed -i '/^\[build\]$/,$d' "$app/Luna.toml"

if [ -d "$root/lib/luna/targets/aarch64-unknown-linux-musl" ] && [ -d "$root/lib/luna/targets/riscv64-unknown-linux-musl" ]; then
    printf '[build]\ntargets = ["linux/amd64", "linux/arm64"]\n' >> "$app/Luna.toml"
    got="$(in_dir "$app" build 2>&1)"
    if [ -x "$app/dist/app-linux-amd64" ] && [ -x "$app/dist/app-linux-arm64" ] &&
       [ "$(echo "$got" | grep -c '^built ')" = 2 ]; then
        pass "build: [build] targets → dist/app-<os>-<arch>, one report per target"
    else fail "build: [build] targets → dist/app-<os>-<arch>, one report per target" "$got"; fi
    qemu="$(command -v qemu-aarch64 || true)"
    if [ -n "$qemu" ]; then
        got="$(env -i "$qemu" "$app/dist/app-linux-arm64" 2>&1)"
        [ "$got" = "Hello, world!" ] && pass "build: the arm64 binary runs (qemu)" || fail "build: the arm64 binary runs (qemu)" "$got"
    fi
    got="$(in_dir "$app" build -t linux/rv64 --target linux/amd64 2>&1)"
    [ -x "$app/dist/app-linux-rv64" ] && echo "$got" | grep -q "^built dist/app-linux-rv64 (linux/rv64, speed)" \
        && pass "build: repeated --target overrides [build] targets" \
        || fail "build: repeated --target overrides [build] targets" "$got"
    got="$(in_dir "$app" build -o x 2>&1)"
    [ $? -ne 0 ] && echo "$got" | grep -q -- "-o needs a single target" && pass "build: -o with several targets is an error" \
        || fail "build: -o with several targets is an error" "$got"
    sed -i '/^\[build\]$/,$d' "$app/Luna.toml"
fi

# --- reproducible builds ----------------------------------------------------------
# Two copies at different paths, built from different directories, each with
# its own cache (so nothing is shared): byte-identical in every mode.
mkdir -p "$out/copy-a" "$out/copy-b/deeper/still"
cp -R "$app" "$out/copy-a/app"
cp -R "$app" "$out/copy-b/deeper/still/app"
for mode in speed size debug; do
    (cd "$out/copy-a/app" && env -i LUNA_CACHE_DIR="$out/cache-a" "$luna" build -q -O "$mode" -o "$out/a-$mode")
    (cd "$out/copy-b/deeper/still/app/src" && env -i LUNA_CACHE_DIR="$out/cache-b" "$luna" build -q -O "$mode" -o "$out/b-$mode")
    if cmp -s "$out/a-$mode" "$out/b-$mode"; then
        pass "reproducible: -O $mode, different paths, directories and caches"
    else fail "reproducible: -O $mode, different paths, directories and caches" \
        "$(cmp "$out/a-$mode" "$out/b-$mode" 2>&1 | head -1)"; fi
done

# --- errors -------------------------------------------------------------------------
got="$(in_dir "$out" build 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q "no Luna.toml" && echo "$got" | grep -q "luna init" \
    && pass "build: outside a project without a file → error that suggests luna init" \
    || fail "build: outside a project without a file → error that suggests luna init" "$got"
cp "$app/Luna.toml" "$out/Luna.toml.bak"
printf '[build]\noptimize = "fast"\n' >> "$app/Luna.toml"
got="$(in_dir "$app/src" build 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q "Luna.toml: build.optimize: must be speed, size or debug" \
    && pass "build: an invalid Luna.toml names the key" || fail "build: an invalid Luna.toml names the key" "$got"
cp "$out/Luna.toml.bak" "$app/Luna.toml"

got="$(cd "$app" && env -i "$luna" build 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "set LUNA_CACHE_DIR" && ! echo "$got" | grep -q "traceback"; then
    pass "build: no cache location is a clean error"
else fail "build: no cache location is a clean error" "$got"; fi

# --- luna run -----------------------------------------------------------------------
got="$(in_dir "$app/tests" run 2>&1)"
[ "$got" = "Hello, world!" ] && pass "run: no arguments runs the project entry, from a subdirectory" \
    || fail "run: no arguments runs the project entry, from a subdirectory" "$got"
got="$(in_dir "$app" run -- Luna 2>&1)"
[ "$got" = "Hello, Luna!" ] && pass "run -- args: arguments go to the program" || fail "run -- args: arguments go to the program" "$got"
got="$(in_dir "$out" run 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q "no Luna.toml" && pass "run: outside a project without a file is an error" \
    || fail "run: outside a project without a file is an error" "$got"

echo
[ "$fails" -eq 0 ] && echo "all project build tests passed" || echo "$fails project build test(s) failed"
exit "$fails"
