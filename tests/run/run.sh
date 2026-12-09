#!/bin/sh
# Tests of `luna run`, the std.x alias, @std.test and @std.cc, with an empty environment.
# Usage: xmake smoke   (or sh tests/run/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cache="${LUNA_TEST_CACHE:-$root/build/tests/cache}" # shared by the tests (tests/README.md)
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
root="$(physical_dir "$root")" # (the spelling luna prints: C:/..., not MSYS's /c/...)
# (the physical path: luna prints real paths, and macOS's /var is /private/var)
out="$(physical_dir "$(mktemp -d)")"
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

# Arguments go to the script's `...`: any number of them (the Lua stack
# has room for 20 at first: luna once crashed past about 40).
printf 'print(select("#", ...), select(1000, ...), #arg)\n' > "$out/many.lua"
got="$(env -i "$luna" run "$out/many.lua" $(seq 1 1000) 2>&1)"
[ "$got" = "$(printf '1000\t1000\t1000')" ] && pass "luna run: a thousand arguments" \
    || fail "luna run: a thousand arguments" "$got"

got="$(env -i "$luna" run "$out/missing.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "^luna: cannot open .*missing.lua"; then
    pass "luna run: a missing script is an error with exit code != 0"
else fail "luna run: a missing script is an error with exit code != 0" "$got"; fi

got="$(env -i "$luna" run tests/build/fixtures/app/main.lua 2>&1)"
[ "$got" = "$(printf 'util\tpkg.sub\thelper:util\tcycle_a\tOK')" ] \
    && pass "luna run: modules next to the entry and in lib/ (from another cwd)" \
    || fail "luna run: modules next to the entry and in lib/ (from another cwd)" "$got"

# @std.fs streams share C's buffers with print and io.write: output keeps
# program order even when stdout is a pipe (fully buffered).
cat > "$out/order.lua" <<'EOF'
local fs = require("@std.fs")
fs.stdout:write("a")
print("b")
io.write("c")
fs.stdout:write("d\n")
fs.stderr:write("e\n")
EOF
got="$(env -i "$luna" run "$out/order.lua" 2>"$out/order.err" | cat)"
[ "$got" = "$(printf 'ab\ncd')" ] && [ "$(cat "$out/order.err")" = "e" ] \
    && pass "@std.fs: fs.stdout, print and io.write keep their order" \
    || fail "@std.fs: fs.stdout, print and io.write keep their order" "$got"
cat > "$out/stdin.lua" <<'EOF'
local fs = require("@std.fs")
print(fs.stdin:read_line(), fs.stdin:read_all())
EOF
got="$(printf 'first\nrest\nof it' | env -i "$luna" run "$out/stdin.lua" 2>&1)"
[ "$got" = "$(printf 'first\trest\nof it')" ] && pass "@std.fs: fs.stdin reads lines and the rest" \
    || fail "@std.fs: fs.stdin reads lines and the rest" "$got"

# Load trace (internals/specs/run-watch.md): every file loaded from disk, as
# absolute paths, appended as loaded; hidden from the program and its children.
app="$(physical_dir tests/build/fixtures/app)"
env -i LUNA_TRACE="$out/trace" "$luna" run tests/build/fixtures/app/main.lua >/dev/null 2>&1
got="$(sort "$out/trace" 2>/dev/null | tr '\n' ' ')"
# cycle_b.lua is only required inside a function that never runs: not loaded.
want="$(printf '%s\n' "$app/main.lua" "$app/util.lua" "$app/pkg/sub.lua" "$app/lib/helper.lua" \
    "$app/cycle_a.lua" | sort | tr '\n' ' ')"
[ "$got" = "$want" ] && pass "trace: the entry and every module, absolute" \
    || fail "trace: the entry and every module, absolute" "$(printf 'got:  %s\nwant: %s' "$got" "$want")"

mkdir -p "$out/traced"
printf 'hello\n' > "$out/traced/data.txt"
printf 'io.write("[", tostring(os.getenv("LUNA_TRACE")), "]")\n' > "$out/traced/child.lua"
cat > "$out/traced/main.lua" <<'EOF'
local embed = require("@std.embed")
embed.file("data.txt")
io.write(tostring(os.getenv("LUNA_TRACE")), " ")
local exe = require("@std.env").executable()
io.write(assert(require("@std.process").output({exe, "run", arg[1]})))
EOF
command rm -f "$out/trace"
got="$(env -i LUNA_TRACE="$out/trace" "$luna" run "$out/traced/main.lua" "$out/traced/child.lua" 2>&1)"
traced="$(sort "$out/trace" | tr '\n' ' ')"
want="$(printf '%s\n' "$out/traced/main.lua" "$out/traced/data.txt" | sort | tr '\n' ' ')"
if [ "$got" = "nil [nil]" ] && [ "$traced" = "$want" ]; then
    pass "trace: @std.embed reads; unset for the program and not passed to its children"
else fail "trace: @std.embed reads; unset for the program and not passed to its children" \
    "$(printf 'output: %s\ntrace:  %s\nwant:   %s' "$got" "$traced" "$want")"; fi

command rm -f "$out/trace"
env -i LUNA_CACHE_DIR="$cache" "$luna" build -q tests/build/fixtures/app/main.lua -o "$out/app-bin" >/dev/null 2>&1
env -i LUNA_TRACE="$out/trace" "$out/app-bin" >/dev/null 2>&1
[ ! -s "$out/trace" ] && pass "trace: a binary loads nothing from disk and traces nothing" \
    || fail "trace: a binary loads nothing from disk and traces nothing" "$(cat "$out/trace")"

# Chunknames are relative to the project root, or to the entry's directory
# for a single file: the same error from any current directory.
first_line() { printf '%s\n' "$1" | head -n 1; }
# (a copy outside the repository: its root has a Luna.toml, so the chunkname of
# a file inside would be relative to it)
mkdir -p "$out/parity" && cp tests/build/fixtures/parity/parity.lua "$out/parity/"
a="$(cd "$out/parity" && env -i "$luna" run parity.lua error 2>&1 >/dev/null)"
b="$(cd / && env -i "$luna" run "$out/parity/parity.lua" error 2>&1 >/dev/null)"
[ "$(first_line "$a")" = "error[E0299]: boom" ] && echo "$a" | grep -q "^  --> parity.lua:3$" && [ "$a" = "$b" ] \
    && pass "luna run: single-file chunknames relative to the entry, from any directory" \
    || fail "luna run: single-file chunknames relative to the entry, from any directory" "$(printf '%s\n---\n%s' "$a" "$b")"

mkdir -p "$out/proj/src/lib"
printf '[package]\nname = "proj"\nversion = "0.1.0"\n' > "$out/proj/Luna.toml"
printf 'local util = require("util")\nutil.boom()\n' > "$out/proj/src/main.lua"
printf 'return {boom = function()\n    error("boom")\nend}\n' > "$out/proj/src/lib/util.lua"
a="$(cd "$out/proj" && env -i "$luna" run src/main.lua 2>&1)"
b="$(cd "$out/proj/src/lib" && env -i "$luna" run ../main.lua 2>&1)"
c="$(cd / && env -i "$luna" run "$out/proj/src/main.lua" 2>&1)"
if [ "$(first_line "$a")" = "error[E0299]: boom" ] && echo "$a" | grep -q "^  --> src/lib/util.lua:2$" \
   && [ "$a" = "$b" ] && [ "$a" = "$c" ] \
   && echo "$a" | grep -q "src/main.lua:2: in main chunk"; then
    pass "luna run: project chunknames relative to the root, from any directory"
else fail "luna run: project chunknames relative to the root, from any directory" "$(printf '%s\n---\n%s\n---\n%s' "$a" "$b" "$c")"; fi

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

printf 'local ok, err = pcall(require, "std.http.internal.status")\nprint(ok, err, #require("@std.http.internal.status") > 0)\n' \
    > "$out/alias_internal.lua"
got="$(env -i "$luna" run "$out/alias_internal.lua" 2>&1)"
case "$got" in
    false*"not found"*true) pass "std.x alias: none for an internal submodule (@std.x.internal.y)" ;;
    *) fail "std.x alias: none for an internal submodule (@std.x.internal.y)" "$got" ;;
esac

printf 'require("std.missing")\n' > "$out/alias_missing.lua"
got="$(env -i "$luna" run "$out/alias_missing.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "module 'std.missing' not found"; then
    pass "std.x alias: a missing module is still a require error"
else fail "std.x alias: a missing module is still a require error" "$got"; fi

# @std.test: live output, messages with file:line, deep eq, raises,
# describe/each and errors outside a test. Tracebacks (errors of the test
# itself) are checked apart: their frames are not part of the contract.
mkdir -p "$out/std" && cp tests/run/fixtures/std_fixture.lua "$out/std/"
f="$out/std/std_fixture.lua" # outside the repository: its chunkname is relative to its own directory
n=std_fixture.lua
got="$(env -i "$luna" run "$f" 2>&1)"; code=$?
expected="$(cat <<EOF
  ✓ passes
  ✗ scalar eq
      $n:12: expected 2, got 3
  ✗ deep eq
      $n:16: at .a[3].x: expected "z", got "y"
  ✗ eq with a message
      $n:20: own message: expected "b", got "a"
  ✓ group > sub > nested
  ✗ group > fails
      $n:27: on purpose
  ✓ one
  ✗ case 2
      $n:31: expected 1, got 2
  ✓ raises
  ✗ raises without an error
      $n:40: expected an error
  ✗ own error
      $n:45: attempt to index local 't' (a nil value)
  ✗ describe that breaks
      $n:49: outside a test
own output
  ✓ after
EOF
)"
filtered="$(echo "$got" | grep -v -e '^      stack traceback:' -e "^      $(printf '\t')")"
[ "$code" -eq 0 ] && [ "$filtered" = "$expected" ] && pass "@std.test: results and messages" \
    || fail "@std.test: results and messages" "$(printf 'code %s\n%s' "$code" "$got")"
trace="$(echo "$got" | sed -n '/^  ✗ own error/,/^  ✗ describe/p')"
if echo "$trace" | grep -q "stack traceback:" && echo "$trace" | grep -q "$n:45: in function" \
   && ! echo "$trace" | grep -q "std/test.lua"; then
    pass "@std.test: an error of the test itself carries a traceback, without @std.test frames"
else fail "@std.test: an error of the test itself carries a traceback, without @std.test frames" "$trace"; fi

printf 'local test = require("std.test")\ntest.eq(1, 2)\n' > "$out/toplevel.lua"
got="$(env -i "$luna" run "$out/toplevel.lua" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "^error\[E0299\]: expected 2, got 1$" && echo "$got" | grep -q "^  --> toplevel.lua:2$"; then
    pass "@std.test: an assertion outside a test is a regular error"
else fail "@std.test: an assertion outside a test is a regular error" "$got"; fi

if log="$(env -i "$luna" run tests/run/cc.lua "$out" 2>&1)"; then pass "@std.cc from Lua"
else fail "@std.cc from Lua" "$log"; fi
got="$(env -i "$out/hello" 2>&1)"
[ "$got" = "hello from C" ] && pass "@std.cc: run what it compiled" || fail "@std.cc: run what it compiled" "$got"

# --- the command line (internals/specs/luna-cli.md) ---------------------------------------
printf 'io.write(table.concat({...}, " "), "\\n")\n' > "$out/args.lua"
got="$(env -i "$luna" run "$out/args.lua" --watch -x 1 2>&1)"
[ "$got" = "--watch -x 1" ] && pass "luna run <file>: flags after the file are the script's" \
    || fail "luna run <file>: flags after the file are the script's" "$got"
got="$(env -i "$luna" run --help 2>&1)"; code=$?
[ $code -eq 0 ] && echo "$got" | grep -q "^Usage: luna run \[options\] \[file\] \[args\.\.\.\]$" \
    && echo "$got" | grep -q "  --watch  *restart it" && pass "luna run --help" || fail "luna run --help" "$got"
got="$(env -i "$luna" run --clear "$out/args.lua" 2>&1)"; code=$?
[ $code -eq 2 ] && [ "$got" = "$(printf "error[E0706]: luna run: --clear needs --watch\n   = help: Run 'luna run --help' for usage.\n   = note: \`luna --explain E0706\`")" ] \
    && pass "luna run --clear without --watch: a usage error" || fail "luna run --clear without --watch: a usage error" "$code $got"
got="$(env -i "$luna" run --bogus 2>&1)"; code=$?
[ $code -eq 2 ] && echo "$got" | grep -q "^error\[E0701\]: luna run: unknown flag --bogus$" \
    && pass "luna run: an unknown flag before the file" || fail "luna run: an unknown flag before the file" "$code $got"
proj="$out/proj"
mkdir -p "$proj/src"
printf '[package]\nname = "p"\nversion = "0.1.0"\n' > "$proj/Luna.toml"
printf 'io.write("entry ", table.concat({...}, " "), "\\n")\n' > "$proj/src/main.lua"
got="$(cd "$proj" && env -i "$luna" run -- -a b 2>&1)"
[ "$got" = "entry -a b" ] && pass "luna run -- <args>: the project's entry with arguments" \
    || fail "luna run -- <args>: the project's entry with arguments" "$got"
got="$(cd "$out" && env -i "$luna" run 2>&1)"; code=$?
[ $code -eq 1 ] && echo "$got" | grep -q "^error\[E0607\]: no script and no Luna.toml" \
    && pass "luna run outside a project: a user error" || fail "luna run outside a project: a user error" "$code $got"
got="$(env -i "$luna" version 2>&1)"
[ "$got" = "$(env -i "$luna" --version 2>&1)" ] && echo "$got" | grep -Eq "^luna [0-9]+\.[0-9]+\.[0-9]+( creciente| [A-ZÁÉÍÓÚ][^ ]+)?( \([0-9a-f]{7}\))?$" \
    && pass "luna version == luna --version" || fail "luna version == luna --version" "$got"
got="$(env -i "$luna" version --verbose 2>&1)"
base="$(grep -m1 '^version' Luna.toml | cut -d'"' -f2)"
ok=1
for field in "version: +$base" "base: +$base$" "name: +" "channel: " "commit: +([0-9a-f]{40}|-)$" "lua: +5\.1\.5$" \
    "llvm: +[0-9]+\.[0-9]+\.[0-9]+$" "target: +[a-z0-9_]+-[a-z]+(-[a-z]+)*$" "backend api: +[0-9]+$"; do
    echo "$got" | grep -Eq "^$field" || ok=0
done
[ $ok = 1 ] \
    && pass "luna version --verbose: every field" || fail "luna version --verbose: every field" "$got"
got="$(env -i "$luna" __complete b 2>&1)"
[ "$got" = "$(printf 'bridge\nbuild\n:none')" ] && pass "completion: luna's commands" || fail "completion: luna's commands" "$got"
env -i "$luna" completion bash | grep -q "complete -F _luna_complete luna" \
    && pass "luna completion bash" || fail "luna completion bash"
got="$(env -i "$luna" bulid 2>&1)"; code=$?
[ $code -eq 2 ] && echo "$got" | grep -q "^error\[E0702\]: luna: unknown command 'bulid' (did you mean 'build'?)$" \
    && pass "a mistyped command: a suggestion" || fail "a mistyped command: a suggestion" "$code $got"

echo
[ "$fails" -eq 0 ] && echo "all Lua tests passed" || echo "$fails Lua test(s) failed"
exit "$fails"
