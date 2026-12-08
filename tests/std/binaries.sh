#!/bin/sh
# tests/std/*_test.lua built with `luna build` and run as binaries, with an
# empty environment: the @std modules must behave the same in a binary as
# under `luna run`. Cross targets run under qemu when their bundle is
# installed and qemu is on the host.
# A standalone @std.test file exits 0 even when a test fails, so a run
# fails on any ✗ line or when no ✓ line was printed. A file whose first
# line is `-- binaries.sh: skip (<reason>)` only runs under `luna run`.
#
# Usage: sh tests/std/binaries.sh [module | tests/std/<file>_test.lua]...   (tests/run.lua runs it)
#   module               only tests/std/<module>_test.lua and <module>_*_test.lua
#   file                 only that test file
#   LUNA=<path>          test another luna
#   LUNA_TEST_TARGETS    the targets (default: linux/amd64 and every cross
#                        target whose bundle and qemu are installed)
#   LUNA_BINARIES_BUILD=<dir>  only build the binaries, into <dir>/<name>-<os>-<arch> (no qemu needed)
#   LUNA_BINARIES_RUN=<dir>    only run the binaries built that way; a target of the host's system and architecture
#                        runs natively (macos/arm64 on a Mac with Apple silicon, windows/amd64 on Windows, in
#                        Git Bash), any other under qemu (CI builds on one runner and runs on several)
#
# A test file that a system cannot run says so in its first lines, and is skipped there by name:
#   -- binaries.sh: skip-on windows,macos (<reason>)
#   LUNA_BINARIES_SHARD=k/n    with LUNA_BINARIES_RUN: only every n-th binary, starting at the k-th (CI splits qemu's slow run)
#   LUNA_TEST_CACHE      the build cache (default build/tests/cache): kept
#                        between runs, as its keys include luna and the sources
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
cache="${LUNA_TEST_CACHE:-$root/build/tests/cache}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
cd "$root"
mkdir -p "$cache"
fails=0

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }

# The tests a system cannot pass yet, by name (tests/std/skips.txt: `<system> <file> | <test name> | <reason>`): a
# failure of one of them is a skip that prints its reason; any other failure counts. `skips_for <system> <file>`.
skips_for() {
    [ -f "$root/tests/std/skips.txt" ] || return 0
    awk -F ' [|] ' -v s="$1" -v f="$2" '!/^#/ && $1 == s " " f { print $2 " | " $3 }' "$root/tests/std/skips.txt"
}

# Runs a command with no input, its output and errors together, and kills it after LUNA_BINARY_TIMEOUT seconds (default
# 600): a test that waits for a terminal or a peer a machine does not have must not hold the whole run.
run_limited() {
    log="$out/.run.$$"
    "$@" > "$log" 2>&1 < /dev/null &
    pid=$!
    ( sleep "${LUNA_BINARY_TIMEOUT:-600}"; kill -9 "$pid" 2>/dev/null ) > /dev/null 2>&1 &
    watchdog=$!
    wait "$pid" 2>/dev/null
    kill "$watchdog" 2>/dev/null
    wait "$watchdog" 2>/dev/null
    cat "$log"
    rm -f "$log"
}

# label, then the command that runs the binary (the label ends with "(<os>/<arch>)")
check() {
    label="$1"; shift
    got="$(run_limited "$@")"
    system="${label##*(}"; system="${system%%/*}"
    stem="${label%% *}"
    list="$out/.skips.$$"
    skips_for "$system" "$stem" > "$list"
    if [ -s "$list" ]; then
        sed 's/ | .*//; s/^/✗ /' "$list" > "$list.pat"
        while IFS= read -r entry; do
            if echo "$got" | LC_ALL=C grep -aqF "✗ ${entry%% | *}"; then echo "skip  $stem ($system): ${entry%% | *}: ${entry#* | }"; fi
        done < "$list"
        got="$(echo "$got" | LC_ALL=C grep -avF -f "$list.pat" || true)"
    fi
    rm -f "$list" "$list.pat"
    if echo "$got" | LC_ALL=C grep -aq "✓" && ! echo "$got" | LC_ALL=C grep -aq "✗"; then
        pass "$label"
    else fail "$label" "$got"; fi
}

qemu_arm64="$(command -v qemu-aarch64 || true)"
qemu_rv64="$(command -v qemu-riscv64 || true)"
build_only="${LUNA_BINARIES_BUILD:-}"
run_only="${LUNA_BINARIES_RUN:-}"
host_arch="$(uname -m)"
case "$(uname -s)" in
    Linux) host_os=linux ;;
    Darwin) host_os=macos ;;
    MINGW* | MSYS* | CYGWIN*) host_os=windows ;;
    *) host_os=unknown ;;
esac
# native <target>: the host runs that target's binaries itself.
native() {
    case "$1:$host_os:$host_arch" in
        linux/amd64:linux:x86_64 | linux/arm64:linux:aarch64 | linux/arm64:linux:arm64 | linux/rv64:linux:riscv64) return 0 ;;
        macos/arm64:macos:arm64 | macos/arm64:macos:aarch64 | macos/amd64:macos:x86_64) return 0 ;;
        windows/amd64:windows:x86_64 | windows/amd64:windows:AMD64) return 0 ;;
    esac
    return 1
}
available() {
    [ -n "$run_only" ] && native "$1" && return 0
    [ -n "$build_only" ] && return 0
    case "$1" in
        linux/amd64) return 0 ;;
        macos/arm64) [ -d "$root/lib/luna/targets/aarch64-apple-darwin" ] && native "$1" ;;
        macos/amd64) [ -d "$root/lib/luna/targets/x86_64-apple-darwin" ] && native "$1" ;;
        windows/amd64) [ -d "$root/lib/luna/targets/x86_64-unknown-windows-gnu" ] && native "$1" ;;
        linux/arm64) [ -d "$root/lib/luna/targets/aarch64-unknown-linux-musl" ] && [ -n "$qemu_arm64" ] ;;
        linux/rv64) [ -d "$root/lib/luna/targets/riscv64-unknown-linux-musl" ] && [ -n "$qemu_rv64" ] ;;
        *) return 1 ;;
    esac
}
# The tests spell their scratch paths /tmp/...: on Windows that is the root of the current drive.
if [ "$host_os" = windows ]; then mkdir -p "$(pwd -W | cut -c1-2)/tmp"; fi
targets=""
for target in ${LUNA_TEST_TARGETS:-linux/amd64 linux/arm64 linux/rv64}; do
    if available "$target"; then targets="$targets $target"
    else echo "skip  $target: no bundle or no qemu"; fi
done

# The files: every one, or those of the modules given.
files=""
if [ $# -eq 0 ]; then
    files="$(ls tests/std/*_test.lua)"
else
    for module in "$@"; do
        case "$module" in
            tests/std/*_test.lua) found="$(ls "$module" 2>/dev/null)" ;;
            *) found="$(ls tests/std/"$module"_test.lua tests/std/"$module"_*_test.lua 2>/dev/null)" ;;
        esac
        [ -n "$found" ] || { echo "binaries.sh: no tests for @std.$module"; exit 2; }
        files="$files $found"
    done
fi

# Files that only make sense under `luna run` say so on their first line.
runnable=""
for file in $files; do
    reason="$(sed -n '1s/^-- binaries.sh: skip (\(.*\))$/\1/p' "$file")"
    if [ -n "$reason" ]; then echo "skip  $(basename "$file" .lua): $reason"
    else runnable="$runnable $file"; fi
done

# skip_reason <file> <target>: why the file's header says that target's system cannot run it (nothing if it can).
skip_reason() {
    system="${2%%/*}"
    sed -n '1,6s/^-- binaries.sh: skip-on \([a-z,]*\) (\(.*\))$/\1 \2/p' "$1" | while read -r systems reason; do
        case ",$systems," in *",$system,"*) echo "$reason" ;; esac
    done
}

# Every file on one target; the number of failures goes to $out/<t>.fails.
run_target() {
    target="$1"
    tag="$(echo "$target" | tr / -)"
    index=0
    for file in $runnable; do
        index=$((index + 1))
        if [ -n "${LUNA_BINARIES_SHARD:-}" ] &&
            [ $((index % ${LUNA_BINARIES_SHARD#*/})) -ne $((${LUNA_BINARIES_SHARD%/*} % ${LUNA_BINARIES_SHARD#*/})) ]; then
            continue
        fi
        name="$(basename "$file" .lua)"
        label="$name ($target)"
        reason="$(skip_reason "$file" "$target")"
        if [ -n "$reason" ]; then echo "skip  $label: $reason"; continue; fi
        exe=""
        case "$target" in windows/*) exe=".exe" ;; esac
        bin="$out/$name-$tag$exe"
        [ -n "$build_only" ] && bin="$build_only/$name-$tag$exe"
        [ -n "$run_only" ] && bin="$run_only/$name-$tag$exe"
        # --no-lint: the tests call @std with wrong values on purpose.
        if [ -z "$run_only" ] && ! log="$(env -i LUNA_CACHE_DIR="$cache" "$luna" build -q --no-lint -t "$target" "$file" -o "$bin" 2>&1)"; then
            # A module the target's system cannot run yet (src/cmd/build/platforms.lua) is a named skip, not a failure.
            if echo "$log" | grep -q "error\[E0413\]"; then
                reason="$(echo "$log" | sed -n 's/^error\[E0413\]: //p' | head -n1)"
                echo "skip  $label: $reason"
                # (the run, on another machine, finds the reason next to where the binary would be)
                [ -n "$build_only" ] && echo "$reason" > "$bin.skipped"
                continue
            fi
            fail "$label: build" "$log"
            continue
        fi
        [ -n "$build_only" ] && continue
        if [ -n "$run_only" ] && [ -f "$bin.skipped" ]; then echo "skip  $label: $(cat "$bin.skipped")"; continue; fi
        if [ -n "$run_only" ] && [ ! -f "$bin" ]; then fail "$label: no binary"; continue; fi
        if native "$target"; then
            case "$target" in
                # (luna runs on Linux only: the other systems' binaries find no luna of theirs; Windows needs SYSTEMROOT)
                # (LUNA_WINDOWS: the Windows luna, when the machine has it (CI's std-windows job))
                windows/*) check "$label" env -i SYSTEMROOT="${SYSTEMROOT:-C:/Windows}" TEMP="${TEMP:-}" TMP="${TMP:-}" LUNA="${LUNA_WINDOWS:-/nonexistent/luna}" LUNA_TARGET="$target" "$bin" ;;
                macos/*) check "$label" env -i LUNA=/nonexistent/luna LUNA_TARGET="$target" "$bin" ;;
                *) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$bin" ;;
            esac
            continue
        fi
        case "$target" in
            linux/amd64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$bin" ;;
            linux/arm64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$qemu_arm64" "$bin" ;;
            linux/rv64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$qemu_rv64" "$bin" ;;
        esac
    done
    echo "$fails" > "$out/$tag.fails"
}

# The targets run side by side (qemu is the slow part); their output is
# printed afterwards, one target after the other.
for target in $targets; do
    tag="$(echo "$target" | tr / -)"
    run_target "$target" > "$out/$tag.log" 2>&1 &
done
wait
for target in $targets; do
    tag="$(echo "$target" | tr / -)"
    cat "$out/$tag.log"
    fails=$((fails + $(cat "$out/$tag.fails" 2>/dev/null || echo 1)))
done

echo
[ "$fails" -eq 0 ] && echo "all @std binary tests passed" || echo "$fails @std binary test(s) failed"
exit "$fails"
