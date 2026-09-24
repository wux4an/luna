#!/bin/sh
# Tests of `luna run`, the std.x alias, @std.test and @std.cc, with an empty environment.
# Usage: xmake smoke   (or sh tests/lua/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
cd "$root"
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }

got="$(env -i "$luna" run /dev/null 2>&1)" && pass "luna run (empty script)" || fail "luna run (empty script)" "$got"

printf 'error("boom")\n' > "$out/error.lua"
got="$(env -i "$luna" run "$out/error.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "boom" && echo "$got" | grep -q "traceback"; then
    pass "luna run: error with a traceback and exit code != 0"
else fail "luna run: error with a traceback and exit code != 0" "$got"; fi

got="$(env -i "$luna" run "$out/missing.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "^luna: cannot open .*missing.lua"; then
    pass "luna run: a missing script is an error with exit code != 0"
else fail "luna run: a missing script is an error with exit code != 0" "$got"; fi

got="$(env -i "$luna" run tests/build/fixtures/app/main.lua 2>&1)"
[ "$got" = "$(printf 'util\tpkg.sub\thelper:util\tcycle_a\tOK')" ] \
    && pass "luna run: modules next to the entry and in lib/ (from another cwd)" \
    || fail "luna run: modules next to the entry and in lib/ (from another cwd)" "$got"

printf 'print(package.path, package.cpath)\n' > "$out/paths.lua"
got="$(env -i "$luna" run "$out/paths.lua" 2>&1)"
[ "$got" = "$(printf '%s/?.lua;%s/lib/?.lua\t' "$out" "$out")" ] \
    && pass "luna run: package.path same as luna build's, no cpath" \
    || fail "luna run: package.path same as luna build's, no cpath" "$got"

printf 'print(arg[0], arg[1], ...)\n' > "$out/args.lua"
got="$(env -i "$luna" run "$out/args.lua" one two 2>&1)"
[ "$got" = "$(printf '%s\tone\tone\ttwo' "$out/args.lua")" ] && pass "luna run: arg and ..." \
    || fail "luna run: arg and ..." "$got"

printf 'print(require("std.cc") == require("@std.cc"), type(require("std.cc").run))\n' > "$out/alias.lua"
got="$(env -i "$luna" run "$out/alias.lua" 2>&1)"
[ "$got" = "$(printf 'true\tfunction')" ] && pass "std.x alias: the same table as @std.x" \
    || fail "std.x alias: the same table as @std.x" "$got"

printf 'require("std.missing")\n' > "$out/alias_missing.lua"
got="$(env -i "$luna" run "$out/alias_missing.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "module 'std.missing' not found"; then
    pass "std.x alias: a missing module is still a require error"
else fail "std.x alias: a missing module is still a require error" "$got"; fi

if log="$(env -i "$luna" run tests/lua/cc.lua "$out" 2>&1)"; then pass "@std.cc from Lua"
else fail "@std.cc from Lua" "$log"; fi
got="$(env -i "$out/hello" 2>&1)"
[ "$got" = "hello from C" ] && pass "@std.cc: run what it compiled" || fail "@std.cc: run what it compiled" "$got"

echo
[ "$fails" -eq 0 ] && echo "all Lua tests passed" || echo "$fails Lua test(s) failed"
exit "$fails"
