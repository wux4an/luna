#!/bin/sh
# Smoke tests of ./luna. Runs with an empty environment (no PATH): proves
# that luna uses nothing from the system. Usage: xmake smoke   (or sh tests/compiler/smoke.sh)
# LUNA=<path> tests another binary (e.g. a bootstrap generation).
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
src="$root/tests/compiler/src"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
fails=0

run() { env -i "$@"; }

check() { # check <name> <command...>: passes if the command exits with 0
    name="$1"; shift
    if log="$("$@" 2>&1)"; then
        echo "ok    $name"
    else
        echo "FAIL  $name"; echo "$log" | sed 's/^/      /'
        fails=$((fails + 1))
    fi
}

expect_output() { # expect_output <name> <expected> <command...>
    name="$1"; expected="$2"; shift 2
    got="$(run "$@" 2>&1)"
    if [ "$got" = "$expected" ]; then echo "ok    $name"; else
        echo "FAIL  $name: expected '$expected', got '$got'"; fails=$((fails + 1)); fi
}

check "version" run "$luna" --version

check "C: compile and link" run "$luna" cc "$src/hello.c" -o "$out/hello_c"
expect_output "C: run" "hello from C" "$out/hello_c"

check "C++: STL and exceptions" run "$luna" c++ -std=c++20 -O2 "$src/hello.cpp" -o "$out/hello_cpp"
expect_output "C++: run" "c++=2
luna=1
exception 3" "$out/hello_cpp"

check "several files, -D, -I" run "$luna" cc -O2 -Wall -Werror -DFACTOR=3 -I"$src/inc" \
    "$src/multi.c" "$src/util.c" -o "$out/multi"
expect_output "several files: run" "42" "$out/multi"

check "-c separately" run "$luna" cc -c -DFACTOR=3 -I"$src/inc" "$src/util.c" -o "$out/util.o"
check "link objects" run "$luna" cc -I"$src/inc" "$src/multi.c" "$out/util.o" -o "$out/multi2"
expect_output "objects: run" "42" "$out/multi2"

warn="$(run "$luna" cc -c "$src/hello.c" -o "$out/w.o" 2>&1)"
if [ -z "$warn" ]; then echo "ok    -c without warnings"; else
    echo "FAIL  -c without warnings:"; echo "$warn" | sed 's/^/      /'; fails=$((fails + 1)); fi

# (the assembly is the machine's: luna compiles for the architecture it runs on)
arch="$("$luna" version --verbose 2>/dev/null | sed -n 's/^target: *\([^-]*\)-.*/\1/p')"
check "assembler (.S, -cc1as)" run "$luna" cc "$src/asm_main.c" "$src/answer_${arch}.S" -o "$out/asm"
check "assembler: run" run "$out/asm"

ln -s "$luna" "$out/clang++"
check "invoked as clang++ (symlink)" run "$out/clang++" -O2 "$src/hello.cpp" -o "$out/via_symlink"
expect_output "clang++: run" "c++=2
luna=1
exception 3" "$out/via_symlink"

if run "$luna" cc -c "$src/broken.c" -o "$out/broken.o" >/dev/null 2>&1; then
    echo "FAIL  compile error: it should fail"; fails=$((fails + 1))
else echo "ok    compile error returns != 0"; fi

for f in "$out/hello_c" "$out/hello_cpp"; do
    segs="$(run "$luna" readelf -lW "$f" 2>&1)"
    if ! echo "$segs" | grep -q LOAD || echo "$segs" | grep -q INTERP; then
        echo "FAIL  $(basename "$f") is not static"; echo "$segs" | sed 's/^/      /'; fails=$((fails + 1)); fi
done

for bundle in "$root"/lib/luna/targets/*; do
    triple="$(basename "$bundle")"
    # (the host's own target, and the Windows and macOS bundles, which have no C++ library yet)
    case "$triple" in x86_64-unknown-linux-*) continue ;; *-windows-* | *-apple-*) continue ;; esac
    check "cross $triple" run "$luna" c++ --target="$triple" -O2 "$src/hello.cpp" -o "$out/cross-$triple"
    qemu="$(command -v "qemu-${triple%%-*}" || true)"
    if [ -n "$qemu" ] && [ -f "$out/cross-$triple" ]; then
        expect_output "cross $triple: run (qemu)" "c++=2
luna=1
exception 3" "$qemu" "$out/cross-$triple"
    fi
done

echo
[ "$fails" -eq 0 ] && echo "all tests passed" || echo "$fails test(s) failed"
exit "$fails"
