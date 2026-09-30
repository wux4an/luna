#!/bin/sh
# Every tests/std/*_test.lua built with `luna build` and run as a binary,
# with an empty environment: the @std modules must behave the same in a
# binary as under `luna run`. Cross targets run under qemu when their
# bundle is installed and qemu is on the host.
# A standalone @std.test file exits 0 even when a test fails, so a run
# fails on any ✗ line or when no ✓ line was printed. A file whose first
# line is `-- binaries.sh: skip (<reason>)` only runs under `luna run`.
# Usage: xmake smoke   (or sh tests/std/binaries.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
cd "$root"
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

targets="linux/amd64"
qemu_arm64="$(command -v qemu-aarch64 || true)"
qemu_rv64="$(command -v qemu-riscv64 || true)"
[ -d "$root/lib/luna/targets/aarch64-unknown-linux-musl" ] && [ -n "$qemu_arm64" ] && targets="$targets linux/arm64"
[ -d "$root/lib/luna/targets/riscv64-unknown-linux-musl" ] && [ -n "$qemu_rv64" ] && targets="$targets linux/rv64"

for file in tests/std/*_test.lua; do
    name="$(basename "$file" .lua)"
    # A file that only makes sense under `luna run` says so on its first line.
    reason="$(sed -n '1s/^-- binaries.sh: skip (\(.*\))$/\1/p' "$file")"
    if [ -n "$reason" ]; then
        echo "skip  $name: $reason"
        continue
    fi
    for target in $targets; do
        label="$name ($target)"
        bin="$out/$name-$(echo "$target" | tr / -)"
        if ! log="$(env -i LUNA_CACHE_DIR="$out/cache" "$luna" build -q -t "$target" "$file" -o "$bin" 2>&1)"; then
            fail "$label: build" "$log"
            continue
        fi
        case "$target" in
            linux/amd64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$bin" ;;
            linux/arm64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$qemu_arm64" "$bin" ;;
            linux/rv64) check "$label" env -i LUNA="$luna" LUNA_TARGET="$target" "$qemu_rv64" "$bin" ;;
        esac
    done
done

echo
[ "$fails" -eq 0 ] && echo "all @std binary tests passed" || echo "$fails @std binary test(s) failed"
exit "$fails"
