#!/bin/sh
# scripts/target.sh <arch> - Materializes the target bundle <arch>-unknown-linux-musl
# from Alpine's packages for that architecture (see internals/compiler.md,
# "Host/target separation").
#
#   lib/luna/targets/<triple>/usr/{include,lib}   standard sysroot
#   lib/luna/targets/<triple>/luna.cfg            driver defaults
#   lib/clang/<ver>/lib/<triple>/                 compiler-rt of the target
#
# It only downloads and extracts files: it installs and emulates nothing, so
# it works for any arch Alpine publishes (x86_64, aarch64, riscv64, ...).
# Branch and versions: scripts/alpine.lock. Idempotent; regenerated when the
# lock changes.
set -eu

arch="${1:-x86_64}"
root="$(cd "$(dirname "$0")/.." && pwd)"
lock="$root/scripts/alpine.lock"
clang_major=22
triple="$arch-unknown-linux-musl"
branch="$(awk '$1 == "branch" { print $2 }' "$lock")"
mirror="${LUNA_ALPINE_MIRROR:-https://dl-cdn.alpinelinux.org/alpine}/$branch"
bundle="$root/lib/luna/targets/$triple"
rtdir="$root/lib/clang/$clang_major/lib/$triple"
cache="$root/.downloads/alpine/$arch"

# The stamp covers the pinned versions and this script: changing either of
# them regenerates the bundle.
lock_sum="$(cat "$lock" "$0" | sha256sum | cut -d' ' -f1)"
test "$(cat "$bundle/.complete" 2>/dev/null)" = "$lock_sum" && exit 0
echo "== target bundle $triple (Alpine $branch) =="

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$cache"

# fetch <package> -> extracts the pinned version into $work/pkg/<package>/.
# The .apk files stay in .downloads/alpine, so regenerating needs no network.
fetch() {
    version="$(awk -v p="$1" '$1 == "target" && $2 == p { print $3 }' "$lock")"
    test -n "$version" || { echo "!! $1 is not in scripts/alpine.lock" >&2; exit 1; }
    apk="$cache/$1-$version.apk"
    if [ ! -f "$apk" ]; then
        curl -fsSL -o "$apk.part" "$mirror/main/$arch/$1-$version.apk" ||
            curl -fsSL -o "$apk.part" "$mirror/community/$arch/$1-$version.apk" || {
            rm -f "$apk.part"
            echo "!! Alpine $branch no longer serves $1-$version for $arch: update scripts/alpine.lock" >&2
            exit 1
        }
        mv "$apk.part" "$apk"
    fi
    mkdir -p "$work/pkg/$1"
    tar -xzf "$apk" -C "$work/pkg/$1" 2>/dev/null
    echo "$1 $version" >> "$work/packages"
}

sysroot_pkgs="musl-dev linux-headers fortify-headers libc++-dev libc++-static
              llvm-libunwind-dev llvm-libunwind-static"
for pkg in $sysroot_pkgs compiler-rt; do
    fetch "$pkg"
done

rm -rf "$bundle" "$rtdir"
mkdir -p "$bundle/usr" "$rtdir"
for pkg in $sysroot_pkgs; do
    cp -R "$work/pkg/$pkg/usr/." "$bundle/usr/"
done
# Static linking only: drop the .so files (and the libc.so -> ld-musl symlink).
find "$bundle/usr/lib" \( -name '*.so' -o -name '*.so.*' \) -exec rm -f {} +

# The driver links C++ with just -lc++. As in standard static installs of
# LLVM, libc++abi is merged into libc++.a. llvm-ar (not binutils' ar)
# because it understands objects of any architecture.
ar="${LUNA_LLVM_ROOT:-/usr/lib/llvm22}/bin/llvm-ar"
"$ar" qcL "$work/libc++.a" "$bundle/usr/lib/libc++.a" "$bundle/usr/lib/libc++abi.a"
"$ar" s "$work/libc++.a"
mv "$work/libc++.a" "$bundle/usr/lib/libc++.a"

# compiler-rt: every static runtime (builtins, sanitizers, profile,
# fuzzer...) and crtbegin/crtend, with the per-target names Clang's driver
# looks for (lib/<triple>/libclang_rt.<x>.a); Alpine publishes them with an
# architecture suffix (libclang_rt.<x>-<arch>.a). The .a.syms files are the
# symbol lists the driver passes along with some runtimes. No .so files:
# luna only produces static binaries.
rt_src="$(find "$work/pkg/compiler-rt" -name "libclang_rt.builtins-$arch.a" | head -n1)"
test -n "$rt_src" || { echo "!! compiler-rt without builtins for $arch" >&2; exit 1; }
for file in "$(dirname "$rt_src")"/*; do
    name="$(basename "$file")"
    case "$name" in
        libclang_rt.*-"$arch".a | libclang_rt.*-"$arch".a.syms | clang_rt.crt*-"$arch".o)
            cp "$file" "$rtdir/$(echo "$name" | sed "s/-$arch\././")" ;;
    esac
done

# Driver defaults for this target. They go in a Clang config (not in argv)
# because that way they do not produce "argument unused" with -c; <CFGDIR>
# makes them relative to the bundle, so the install can be moved. --ld-path
# only has to exist: luna replaces the link executable with itself, and
# /proc/self/exe is always the luna that is running.
cat > "$bundle/luna.cfg" <<EOF
--sysroot=<CFGDIR>
-resource-dir=<CFGDIR>/../../../clang/$clang_major
-rtlib=compiler-rt
-unwindlib=libunwind
-stdlib=libc++
-fuse-ld=lld
--ld-path=/proc/self/exe
-static
EOF

cp "$work/packages" "$bundle/.packages"
echo "$lock_sum" > "$bundle/.complete"
echo "   done: $(tr '\n' ' ' < "$bundle/.packages")"
