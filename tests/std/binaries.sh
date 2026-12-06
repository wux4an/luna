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
#   LUNA_BINARIES_RUN=<dir>    only run the binaries built that way; a target of the host's architecture runs
#                        natively, any other under qemu (CI builds on one runner and runs on several)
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

# label, then the command that runs the binary
check() {
    label="$1"; shift
    got="$("$@" 2>&1)"
    if echo "$got" | grep -q "✓" && ! echo "$got" | grep -q "✗"; then
        pass "$label"
    else fail "$label" "$got"; fi
}

qemu_arm64="$(command -v qemu-aarch64 || true)"
qemu_rv64="$(command -v qemu-riscv64 || true)"
build_only="${LUNA_BINARIES_BUILD:-}"
run_only="${LUNA_BINARIES_RUN:-}"
host_arch="$(uname -m)"
# native <target>: the host runs that target's binaries itself.
native() {
    case "$1:$host_arch" in
        linux/amd64:x86_64 | linux/arm64:aarch64 | linux/arm64:arm64 | linux/rv64:riscv64) return 0 ;;
    esac
    return 1
}
available() {
    [ -n "$run_only" ] && native "$1" && return 0
    [ -n "$build_only" ] && return 0
    case "$1" in
        linux/amd64) return 0 ;;
        linux/arm64) [ -d "$root/lib/luna/targets/aarch64-unknown-linux-musl" ] && [ -n "$qemu_arm64" ] ;;
        linux/rv64) [ -d "$root/lib/luna/targets/riscv64-unknown-linux-musl" ] && [ -n "$qemu_rv64" ] ;;
        *) return 1 ;;
    esac
}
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
        bin="$out/$name-$tag"
        [ -n "$build_only" ] && bin="$build_only/$name-$tag"
        [ -n "$run_only" ] && bin="$run_only/$name-$tag"
        # --no-lint: the tests call @std with wrong values on purpose.
        if [ -z "$run_only" ] && ! log="$(env -i LUNA_CACHE_DIR="$cache" "$luna" build -q --no-lint -t "$target" "$file" -o "$bin" 2>&1)"; then
            fail "$label: build" "$log"
            continue
        fi
        [ -n "$build_only" ] && continue
        if [ -n "$run_only" ] && [ ! -f "$bin" ]; then fail "$label: no binary"; continue; fi
        if native "$target"; then
            check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$bin"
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
