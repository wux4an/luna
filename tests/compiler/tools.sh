#!/bin/sh
# Toolchain tools (ar, ranlib, objcopy, strip, nm, readelf) and compiler-rt
# runtimes, with an empty environment: nothing from the host.
# Usage: xmake smoke   (or sh tests/compiler/tools.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
src="$root/tests/compiler/src"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
fails=0
# macOS programs are Mach-O and Windows ones PE: what needs ELF files, and the Linux compiler-rt runtimes (the bundles of
# both carry the builtins only), is skipped there with the reason (internals/specs/release-pipeline.md, phase 5b, stage 3)
macos=0; exe=""; format=""
case "$(uname -s)" in
    Darwin) macos=1; format="Mach-O" ;;
    MINGW*|MSYS*|CYGWIN*) macos=1; exe=".exe"; format="PE" ;;
esac
skip() { echo "skip  $1 ($2)"; }

pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/      /'; fails=$((fails + 1)); }
run() { env -i "$@"; }

# --- ar / ranlib -----------------------------------------------------------------
run "$luna" cc -c -DFACTOR=3 -I"$src/inc" "$src/util.c" -o "$out/util.o" 2>/dev/null
if log="$(run "$luna" ar rcs "$out/libutil.a" "$out/util.o" 2>&1)"; then
    if log="$(run "$luna" cc -I"$src/inc" "$src/multi.c" -L"$out" -lutil -o "$out/with_lib" 2>&1)"; then
        got="$(run "$out/with_lib" 2>&1)"
        [ "$got" = "42" ] && pass "ar rcs: the library links and the program runs" \
            || fail "ar rcs: the library links and the program runs" "$got"
    else fail "ar rcs: link with the library" "$log"; fi
else fail "ar rcs: creates the library" "$log"; fi

got="$(run "$luna" ar t "$out/libutil.a" 2>&1)"
[ "$got" = "util.o" ] && pass "ar t: lists the members" || fail "ar t: lists the members" "$got"

if run "$luna" ar rc "$out/libnoindex.a" "$out/util.o" >/dev/null 2>&1 &&
   log="$(run "$luna" ranlib "$out/libnoindex.a" 2>&1)" &&
   log="$(run "$luna" cc -I"$src/inc" "$src/multi.c" -L"$out" -lnoindex -o "$out/with_ranlib" 2>&1)"; then
    got="$(run "$out/with_ranlib" 2>&1)"
    [ "$got" = "42" ] && pass "ar rc + ranlib: the library links" || fail "ar rc + ranlib: the library links" "$got"
else fail "ar rc + ranlib" "$log"; fi

for tool in ar ranlib; do
    ln -s "$luna" "$out/$tool"
done
if run "$out/ar" rcs "$out/libsym.a" "$out/util.o" 2>/dev/null && run "$out/ranlib" "$out/libsym.a" 2>/dev/null &&
   [ "$(run "$out/ar" t "$out/libsym.a" 2>&1)" = "util.o" ]; then
    pass "ar and ranlib invoked through a symlink"
else fail "ar and ranlib invoked through a symlink"; fi

# --- objcopy / strip ---------------------------------------------------------------
size_of() { wc -c < "$1"; }
run "$luna" cc -O0 "$src/hello.c" -o "$out/hello_syms$exe" 2>/dev/null
if log="$(run "$luna" strip -o "$out/hello_stripped$exe" "$out/hello_syms$exe" 2>&1)"; then
    got="$(run "$out/hello_stripped$exe" 2>&1)"
    if [ "$(size_of "$out/hello_stripped$exe")" -lt "$(size_of "$out/hello_syms$exe")" ] && [ "$got" = "hello from C" ]; then
        pass "strip: shrinks the binary and it still runs"
    else fail "strip: shrinks the binary and it still runs" "$got"; fi
else fail "strip" "$log"; fi

run "$luna" cc -g -c "$src/hello.c" -o "$out/hello_g.o" 2>/dev/null
if log="$(run "$luna" objcopy --strip-debug "$out/hello_g.o" "$out/hello_nodebug.o" 2>&1)" &&
   log="$(run "$luna" cc "$out/hello_nodebug.o" -o "$out/hello_nodebug" 2>&1)"; then
    got="$(run "$out/hello_nodebug" 2>&1)"
    if [ "$(size_of "$out/hello_nodebug.o")" -lt "$(size_of "$out/hello_g.o")" ] && [ "$got" = "hello from C" ]; then
        pass "objcopy --strip-debug: removes debug info and the object still links"
    else fail "objcopy --strip-debug: removes debug info and the object still links" "$got"; fi
else fail "objcopy --strip-debug" "$log"; fi

for tool in strip objcopy; do ln -s "$luna" "$out/$tool"; done
if run "$out/strip" -o "$out/hello_sym_strip" "$out/hello_syms$exe" 2>/dev/null &&
   run "$out/objcopy" --strip-debug "$out/hello_g.o" "$out/hello_sym_objcopy.o" 2>/dev/null; then
    pass "strip and objcopy invoked through a symlink"
else fail "strip and objcopy invoked through a symlink"; fi

# --- nm / readelf ------------------------------------------------------------------
got="$(run "$luna" nm "$out/util.o" 2>&1)"
echo "$got" | grep -Eq " T _?util_value$" && pass "nm: lists the defined symbol" || fail "nm: lists the defined symbol" "$got"

got="$(run "$luna" nm -u "$out/hello_g.o" 2>&1)"
echo "$got" | grep -Eq "( U |^ *)_?(puts|printf)$" && pass "nm -u: lists the undefined symbols" \
    || fail "nm -u: lists the undefined symbols" "$got"

if [ $macos = 1 ]; then
    skip "readelf -h, readelf -l, strip: removes .symtab, objcopy: removes the .debug_* sections" "$format files, not ELF"
else
    got="$(run "$luna" readelf -h "$out/hello_syms$exe" 2>&1)"
    host_arch="$("$luna" version --verbose 2>/dev/null | sed -n 's/^target: *\([^-]*\)-.*/\1/p')"
    case "$host_arch" in aarch64) machine="AArch64" ;; riscv64) machine="RISC-V" ;; *) machine="Advanced Micro Devices X86-64" ;; esac
    echo "$got" | grep -q "$machine" && echo "$got" | grep -q "EXEC\|DYN" \
        && pass "readelf -h: reads the ELF header" || fail "readelf -h: reads the ELF header" "$got"

    got="$(run "$luna" readelf -lW "$out/hello_syms$exe" 2>&1)"
    echo "$got" | grep -q "LOAD" && ! echo "$got" | grep -q "INTERP" \
        && pass "readelf -l: static, no INTERP" || fail "readelf -l: static, no INTERP" "$got"

    # strip and objcopy, checked section by section with luna readelf.
    sections() { run "$luna" readelf -SW "$1" 2>&1; }
    if sections "$out/hello_syms$exe" | grep -q " \.symtab " && ! sections "$out/hello_stripped$exe" | grep -q " \.symtab "; then
        pass "strip: removes .symtab"
    else fail "strip: removes .symtab" "$(sections "$out/hello_stripped$exe")"; fi
    if sections "$out/hello_g.o" | grep -q " \.debug_info " && ! sections "$out/hello_nodebug.o" | grep -q " \.debug_"; then
        pass "objcopy --strip-debug: removes the .debug_* sections"
    else fail "objcopy --strip-debug: removes the .debug_* sections" "$(sections "$out/hello_nodebug.o")"; fi

fi

if [ $macos = 1 ]; then
    skip "nm and readelf invoked through a symlink" "readelf reads ELF files"
else
    for tool in nm readelf; do ln -s "$luna" "$out/$tool"; done
    if run "$out/nm" "$out/util.o" 2>/dev/null | grep -q "util_value" &&
       run "$out/readelf" -h "$out/util.o" 2>/dev/null | grep -q "REL"; then
        pass "nm and readelf invoked through a symlink"
    else fail "nm and readelf invoked through a symlink"; fi

fi

# --- luna --help -------------------------------------------------------------------
# Like zig -h: Luna's commands and the drop-in tools, separately.
help="$(run "$luna" --help 2>&1)"
luna_cmds="$(echo "$help" | sed -n '/^Commands:/,/^[^ C]/p' | sed -n 's/^  \([a-z+]*\)  .*/\1/p' | tr '\n' ' ')"
drop_in="$(echo "$help" | sed -n '/^Drop-in tools/,/^[^ D]/p' | sed -n 's/^  \([a-z+]*\)  .*/\1/p' | tr '\n' ' ')"
[ "$luna_cmds" = "run build graph test init task add tidy lint fmt lsp doc repl bridge version completion help " ] && pass "--help: Luna's commands" || fail "--help: Luna's commands" "$help"
[ "$drop_in" = "cc c++ ar ranlib objcopy strip nm readelf dlltool " ] && pass "--help: drop-in tools apart" \
    || fail "--help: drop-in tools apart" "$help"
for tool in $drop_in; do
    # (llvm-dlltool has no --version, and its --help exits with 1: it must name itself)
    if [ "$tool" = dlltool ]; then
        run "$luna" dlltool --help 2>&1 | grep -q llvm-dlltool || fail "--help: luna dlltool --help answers"
    else
        run "$luna" "$tool" --version >/dev/null 2>&1 || fail "--help: luna $tool --version answers"
    fi
done
[ "$(run "$luna" help 2>&1)" = "$help" ] && pass "luna help == luna --help" || fail "luna help == luna --help"
run "$luna" version 2>&1 | grep -q "^luna " && pass "luna version" || fail "luna version"
run "$luna" >/dev/null 2>&1 && fail "luna without a command: exits with an error" || pass "luna without a command: exits with an error"

# --- compiler-rt
if [ $macos = 1 ]; then
    skip "UBSan, --coverage, -fprofile-instr-generate, safe-stack and the rejected sanitizers" "the $format target's bundle has no compiler-rt runtimes beyond the builtins"
else
     ---------------------------------------------------------------
    cat > "$out/overflow.c" <<'EOF'
#include <limits.h>
int main(int argc, char **argv) { int x = INT_MAX; x += argc; return x == 0; }
EOF
    if log="$(run "$luna" cc -fsanitize=signed-integer-overflow "$out/overflow.c" -o "$out/ubsan" 2>&1)"; then
        got="$(run "$out/ubsan" 2>&1)"
        echo "$got" | grep -q "runtime error: signed integer overflow" \
            && pass "UBSan: detects the overflow at runtime" || fail "UBSan: detects the overflow at runtime" "$got"
    else fail "UBSan: links" "$log"; fi

    if log="$(run "$luna" cc -fsanitize=undefined -fsanitize-minimal-runtime "$out/overflow.c" -o "$out/ubsan_min" 2>&1)"; then
        got="$(run "$out/ubsan_min" 2>&1)"
        echo "$got" | grep -q "ubsan: add-overflow" \
            && pass "UBSan (minimal runtime): detects the overflow" || fail "UBSan (minimal runtime): detects the overflow" "$got"
    else fail "UBSan (minimal runtime): links" "$log"; fi

    mkdir -p "$out/cov"
    if log="$(run "$luna" cc --coverage -c "$src/hello.c" -o "$out/cov/hello.o" 2>&1 &&
              run "$luna" cc --coverage "$out/cov/hello.o" -o "$out/cov/hello" 2>&1)"; then
        run "$out/cov/hello" >/dev/null 2>&1
        [ -f "$out/cov/hello.gcda" ] && pass "--coverage: writes the .gcda" || fail "--coverage: writes the .gcda" "$(ls "$out/cov")"
    else fail "--coverage: links" "$log"; fi

    if log="$(run "$luna" cc -fprofile-instr-generate "$src/hello.c" -o "$out/prof" 2>&1)"; then
        run LLVM_PROFILE_FILE="$out/hello.profraw" "$out/prof" >/dev/null 2>&1
        [ -s "$out/hello.profraw" ] && pass "-fprofile-instr-generate: writes the .profraw" \
            || fail "-fprofile-instr-generate: writes the .profraw"
    else fail "-fprofile-instr-generate: links" "$log"; fi

    for bundle in "$root"/lib/luna/targets/*; do
        arch="$(basename "$bundle")"; arch="${arch%%-*}"
        [ "$arch" = x86_64 ] && continue
        qemu="$(command -v "qemu-$arch" || true)"
        [ -n "$qemu" ] || continue
        if log="$(run "$luna" cc --target="$arch-linux-musl" -fsanitize=signed-integer-overflow \
                "$out/overflow.c" -o "$out/ubsan-$arch" 2>&1)"; then
            got="$(run "$qemu" "$out/ubsan-$arch" 2>&1)"
            echo "$got" | grep -q "runtime error: signed integer overflow" \
                && pass "UBSan cross $arch: detects the overflow (qemu)" || fail "UBSan cross $arch (qemu)" "$got"
        else fail "UBSan cross $arch: links" "$log"; fi
    done

    # (compiler-rt has no safe-stack runtime for riscv64)
    if [ "$host_arch" = riscv64 ]; then echo "skip  safe-stack: no runtime for riscv64"
    elif log="$(run "$luna" cc -fsanitize=safe-stack "$src/hello.c" -o "$out/safestack" 2>&1)"; then
        got="$(run "$out/safestack" 2>&1)"
        [ "$got" = "hello from C" ] && pass "safe-stack: links and runs" || fail "safe-stack: links and runs" "$got"
    else fail "safe-stack: links" "$log"; fi

    # These runtimes need the dynamic loader (or intercept functions with
    # dlsym): in a static binary they fail to link or produce a broken
    # binary. luna has to reject them before linking, with its own message.
    for flag in -fsanitize=address -fsanitize=thread -fsanitize=memory -fsanitize=leak \
                -fsanitize=realtime -fsanitize=fuzzer -fmemory-profile; do
        got="$(run "$luna" cc "$flag" "$src/hello.c" -o "$out/rejected" 2>&1)"
        if [ $? -ne 0 ] && echo "$got" | grep -q "is not supported in static binaries" \
            && ! echo "$got" | grep -q "ld.lld"; then
            pass "$flag: rejected before linking, with a clear message"
        else fail "$flag: rejected before linking, with a clear message" "$got"; fi
    done
    [ -e "$out/rejected" ] && fail "rejected sanitizers: leave no binary" || pass "rejected sanitizers: leave no binary"

    got="$(run "$luna" cc -fsanitize=address -c "$src/hello.c" -o "$out/asan.o" 2>&1)" \
        && pass "-fsanitize=address with -c: compiles (the rejection happens at link time)" \
        || fail "-fsanitize=address with -c: compiles (the rejection happens at link time)" "$got"

fi

echo
[ "$fails" -eq 0 ] && echo "all tool tests passed" || echo "$fails tool test(s) failed"
exit "$fails"
