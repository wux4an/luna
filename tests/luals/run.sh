#!/bin/sh
# Tests of LuaLS as luna builds and installs it (internals/specs/luals.md):
# tests/luals/*_test.lua with `luna test` and an empty environment.
# Usage: xmake smoke luals   (or sh tests/luals/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/luals)"
[ -n "$targets" ] || { echo "no luals test asked for"; exit 0; }

# The cross binaries (xmake luals <arch>) run under qemu when it is there.
qemu_aarch64="$(command -v qemu-aarch64 || true)"
qemu_riscv64="$(command -v qemu-riscv64 || true)"
if env -i LUNA="$luna" LUNA_CACHE_DIR="$cache" QEMU_AARCH64="$qemu_aarch64" QEMU_RISCV64="$qemu_riscv64" "$luna" test $targets; then
    echo; echo "all luals tests passed"
else
    echo; echo "luals test(s) failed"; exit 1
fi
