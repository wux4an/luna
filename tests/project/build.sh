#!/bin/sh
# Project mode of `luna build` and `luna run`, with an empty environment
# (internals/specs/build-project.md).
# Usage: xmake smoke   (or sh tests/project/build.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cache="${LUNA_TEST_CACHE:-$root/build/tests/cache}" # shared by the tests (tests/README.md)
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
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
host_os_arch="$(echo "$got" | sed -n 's|^☾ luna build  app 0.1.0 · speed · \([a-z0-9/]*\)$|\1|p')"
[ -n "$host_os_arch" ] && echo "$got" | grep -q "^  ✓ resolve     lua: src/main.lua + 1 module" \
    && echo "$got" | grep -q "^  ✓ compile     [0-9]* objects\?$" && echo "$got" | grep -q "^  ✓ link        [0-9]* KB$" \
    && echo "$got" | grep -q "^● built app 0.1.0 in [0-9.]* s$" && echo "$got" | grep -q "^  dist/app   [0-9]* KB$" \
    && ! echo "$got" | grep -q "$(printf '\033')" \
    && pass "build: header, steps and summary (plain lines on a pipe)" \
    || fail "build: header, steps and summary (plain lines on a pipe)" "$got"

command rm -f "$app/dist/app"
got="$(in_dir "$app/src" build 2>&1)"
[ -x "$app/dist/app" ] && echo "$got" | grep -q "^  ../dist/app " \
    && pass "build: from a subdirectory, paths shown relative to it" \
    || fail "build: from a subdirectory, paths shown relative to it" "$got"

got="$(in_dir "$app" build -q 2>&1)"
[ -z "$got" ] && pass "build -q: no report" || fail "build -q: no report" "$got"

got="$(in_dir "$app" build -O size 2>&1)"
echo "$got" | grep -q "^☾ luna build  app 0.1.0 · size · $host_os_arch$" && pass "build: flags override Luna.toml" \
    || fail "build: flags override Luna.toml" "$got"

printf '\n[build]\noptimize = "debug"\noutput = "out/bin"\n' >> "$app/Luna.toml"
got="$(in_dir "$app" build 2>&1)"
[ -x "$app/out/bin/app" ] && echo "$got" | grep -q "^☾ luna build  app 0.1.0 · debug · $host_os_arch$" && echo "$got" | grep -q "^  out/bin/app " \
    && pass "build: [build] output and optimize" || fail "build: [build] output and optimize" "$got"
sed -i '/^\[build\]$/,$d' "$app/Luna.toml"

if [ -d "$root/lib/luna/targets/aarch64-unknown-linux-musl" ] && [ -d "$root/lib/luna/targets/riscv64-unknown-linux-musl" ]; then
    printf '[build]\ntargets = ["linux/amd64", "linux/arm64"]\n' >> "$app/Luna.toml"
    got="$(in_dir "$app" build 2>&1)"
    if [ -x "$app/dist/app-linux-amd64" ] && [ -x "$app/dist/app-linux-arm64" ] &&
       echo "$got" | grep -q "^☾ luna build  app 0.1.0 · speed · 2 targets$" &&
       echo "$got" | grep -q "^  ✓ link linux/arm64  " && echo "$got" | grep -q "^  dist/app-linux-arm64 " &&
       [ "$(echo "$got" | grep -c '^  ✓ link ')" = 2 ]; then
        pass "build: [build] targets → dist/app-<os>-<arch>, one link per target"
    else fail "build: [build] targets → dist/app-<os>-<arch>, one link per target" "$got"; fi
    qemu="$(command -v qemu-aarch64 || true)"
    if [ -n "$qemu" ]; then
        got="$(env -i "$qemu" "$app/dist/app-linux-arm64" 2>&1)"
        [ "$got" = "Hello, world!" ] && pass "build: the arm64 binary runs (qemu)" || fail "build: the arm64 binary runs (qemu)" "$got"
    fi
    got="$(in_dir "$app" build -t linux/rv64 --target linux/amd64 2>&1)"
    [ -x "$app/dist/app-linux-rv64" ] && echo "$got" | grep -q "^  dist/app-linux-rv64 " \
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

# The same with a build.lua (a generated module and a native module from C):
# the script runs in each copy, with its own cache, and the binaries are equal.
bapp="$out/bapp"
mkdir -p "$bapp/src" "$bapp/c"
printf '[package]\nname = "bapp"\nversion = "0.2.0"\n' > "$bapp/Luna.toml"
cat > "$bapp/build.lua" <<'LUA'
local build = require("@std.build")
build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")
build.native("fast", build.cc({ sources = { "c/fast.c" }, defines = { "ANSWER=42" } }))
LUA
cat > "$bapp/c/fast.c" <<'C'
#include <lua.h>
#include <lauxlib.h>
static int answer(lua_State *L) { lua_pushinteger(L, ANSWER); return 1; }
int luaopen_fast(lua_State *L) { lua_newtable(L); lua_pushcfunction(L, answer); lua_setfield(L, -2, "answer"); return 1; }
C
cat > "$bapp/src/main.lua" <<'LUA'
local embed = require("@std.embed")
print(require("version"), require("fast").answer(), (embed.file("@build/banner.txt"):gsub("\n", "")))
LUA
mkdir -p "$out/copy-c" "$out/copy-d/deeper/still"
cp -R "$bapp" "$out/copy-c/bapp"
cp -R "$bapp" "$out/copy-d/deeper/still/bapp"
for mode in speed size debug; do
    (cd "$out/copy-c/bapp" && env -i LUNA_CACHE_DIR="$out/cache-c" "$luna" build -q -O "$mode" -o "$out/c-$mode")
    (cd "$out/copy-d/deeper/still/bapp/src" && env -i LUNA_CACHE_DIR="$out/cache-d" "$luna" build -q -O "$mode" -o "$out/d-$mode")
    if cmp -s "$out/c-$mode" "$out/d-$mode" && [ "$("$out/c-$mode")" = "0.2.0	42	built by luna" ]; then
        pass "reproducible with build.lua (module, file, native C): -O $mode, different paths and caches"
    else fail "reproducible with build.lua (module, file, native C): -O $mode, different paths and caches" \
        "$(cmp "$out/c-$mode" "$out/d-$mode" 2>&1 | head -1)"; fi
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
