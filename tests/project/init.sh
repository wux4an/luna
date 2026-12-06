#!/bin/sh
# Tests of `luna init`, with an empty environment (internals/specs/luna-init.md).
# Usage: xmake smoke   (or sh tests/project/init.sh). LUNA=<path> tests another binary.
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
init() { (cd "$1" && shift && env -i LUNA_CACHE_DIR="$cache" "$luna" init "$@"); }

# --- a new project works right away ---------------------------------------------
if log="$(init "$out" app 2>&1)"; then
    missing=""
    for f in Luna.toml README.md .gitignore .editorconfig .luarc.json src/main.lua src/greet.lua tests/greet_test.lua \
             .git/HEAD .git/config .git/description .git/info/exclude; do
        [ -f "$out/app/$f" ] || missing="$missing $f"
    done
    for d in .git/objects/info .git/objects/pack .git/refs/heads .git/refs/tags; do
        [ -d "$out/app/$d" ] || missing="$missing $d/"
    done
    [ -z "$missing" ] && pass "init app: creates the project files and an empty git repository" \
        || fail "init app: creates the project files and an empty git repository" "missing:$missing"
    [ "$(cat "$out/app/.git/HEAD")" = "ref: refs/heads/main" ] && pass "init: .git/HEAD points to main" \
        || fail "init: .git/HEAD points to main" "$(cat "$out/app/.git/HEAD")"
    echo "$log" | grep -q "cd app" && echo "$log" | grep -q "luna test" \
        && pass "init: prints the files and the next steps" || fail "init: prints the files and the next steps" "$log"
else fail "init app" "$log"; fi

got="$(cd "$out/app" && env -i "$luna" run src/main.lua 2>&1)"
[ "$got" = "Hello, world!" ] && pass "the new project runs" || fail "the new project runs" "$got"

got="$(cd "$out/app" && env -i "$luna" fmt --check 2>&1)"
[ $? -eq 0 ] && pass "the new project is already formatted (luna fmt --check)" \
    || fail "the new project is already formatted (luna fmt --check)" "$got"
got="$(cd "$out/app" && env -i "$luna" run src/main.lua Luna 2>&1)"
[ "$got" = "Hello, Luna!" ] && pass "the new project reads its arguments" || fail "the new project reads its arguments" "$got"
if got="$(cd "$out/app" && env -i "$luna" test tests 2>&1)"; then
    pass "the new project's tests pass (tests require modules from src/)"
else fail "the new project's tests pass (tests require modules from src/)" "$got"; fi
if got="$(cd "$out/app" && env -i LUNA_CACHE_DIR="$cache" "$luna" task check 2>&1)" &&
   echo "$got" | grep -q "▸ fmt" && echo "$got" | grep -q "▸ lint" && echo "$got" | grep -q "▸ test" &&
   echo "$got" | grep -q "▸ check"; then
    pass "the new project's check task passes (luna task check)"
else fail "the new project's check task passes (luna task check)" "$got"; fi
if log="$(cd "$out/app" && env -i LUNA_CACHE_DIR="$cache" "$luna" build src/main.lua -o dist/app 2>&1)" &&
   [ "$(env -i "$out/app/dist/app" 2>&1)" = "Hello, world!" ]; then
    pass "the new project builds"
else fail "the new project builds" "$log"; fi

if command -v git >/dev/null 2>&1; then
    got="$(git -C "$out/app" status --porcelain 2>&1)"
    [ $? -eq 0 ] && echo "$got" | grep -q "Luna.toml" && pass "init: git accepts the repository" \
        || fail "init: git accepts the repository" "$got"
fi

# --- names ------------------------------------------------------------------------
mkdir -p "$out/My App"
got="$(init "$out/My App" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "not a valid package name" && echo "$got" | grep -q -- "--name"; then
    pass "init: an invalid directory name asks for --name"
else fail "init: an invalid directory name asks for --name" "$got"; fi
[ -z "$(ls -A "$out/My App")" ] && pass "init: nothing written on error" || fail "init: nothing written on error"
if init "$out/My App" --name my-app >/dev/null 2>&1 && grep -q '^name = "my-app"$' "$out/My App/Luna.toml"; then
    pass "init --name"
else fail "init --name"; fi
got="$(init "$out" --name Bad bad 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q 'invalid package name "Bad"' && pass "init: --name is validated" \
    || fail "init: --name is validated" "$got"

# --- never overwrites -------------------------------------------------------------
mkdir -p "$out/existing/src"
printf 'mine\n' > "$out/existing/README.md"
printf 'print("mine")\n' > "$out/existing/src/main.lua"
got="$(init "$out/existing" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "README.md" && echo "$got" | grep -q "src/main.lua" &&
   [ "$(cat "$out/existing/README.md")" = "mine" ] && [ ! -e "$out/existing/Luna.toml" ]; then
    pass "init: conflicts are listed and nothing is written"
else fail "init: conflicts are listed and nothing is written" "$got"; fi

mkdir -p "$out/brokenlink"
ln -s missing-target "$out/brokenlink/README.md"
got="$(init "$out/brokenlink" 2>&1)"
if [ $? -ne 0 ] && echo "$got" | grep -q "README.md" && [ -L "$out/brokenlink/README.md" ] &&
   [ ! -e "$out/brokenlink/missing-target" ]; then
    pass "init: a broken link with a template's name is a conflict (never written through)"
else fail "init: a broken link with a template's name is a conflict (never written through)" "$got"; fi

mkdir -p "$out/nonempty"
printf 'notes\n' > "$out/nonempty/notes.txt"
init "$out/nonempty" >/dev/null 2>&1 && [ -f "$out/nonempty/Luna.toml" ] && [ "$(cat "$out/nonempty/notes.txt")" = "notes" ] \
    && pass "init: a non-empty directory without conflicts is fine" || fail "init: a non-empty directory without conflicts is fine"

# --- nesting and git ----------------------------------------------------------------
mkdir -p "$out/app/sub"
got="$(init "$out/app/sub" 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q "already inside the project" && pass "init: refuses inside another project" \
    || fail "init: refuses inside another project" "$got"

got="$(init "$out/app" 2>&1)"
[ $? -ne 0 ] && echo "$got" | grep -q "is already a project" && pass "init: refuses an existing project" \
    || fail "init: refuses an existing project" "$got"

mkdir -p "$out/repo/.git" "$out/repo/inner"
init "$out/repo/inner" >/dev/null 2>&1 && [ ! -e "$out/repo/inner/.git" ] \
    && pass "init: no .git inside an existing repository" || fail "init: no .git inside an existing repository"
mkdir -p "$out/nogit"
init "$out/nogit" --no-git >/dev/null 2>&1 && [ -f "$out/nogit/Luna.toml" ] && [ ! -e "$out/nogit/.git" ] \
    && pass "init --no-git" || fail "init --no-git"

echo
[ "$fails" -eq 0 ] && echo "all luna init tests passed" || echo "$fails luna init test(s) failed"
exit "$fails"
