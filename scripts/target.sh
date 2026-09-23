#!/bin/sh
# scripts/target.sh <arch> - Materializes the target bundle <arch>-unknown-linux-musl
# from Alpine's packages for that architecture (see CONCLUSION.md,
# "Host/target separation").
#
#   lib/luna/targets/<triple>/usr/{include,lib}   standard sysroot
#   lib/luna/targets/<triple>/luna.cfg            driver defaults
#   lib/clang/<ver>/lib/<triple>/                 compiler-rt of the target
#
# It only downloads and extracts files: it installs and emulates nothing, so
# it works for any arch Alpine publishes (x86_64, aarch64, riscv64, ...).
# Idempotent; to regenerate, delete lib/luna/targets/<triple>/.
set -eu

arch="${1:-x86_64}"
root="$(cd "$(dirname "$0")/.." && pwd)"
clang_major=22
triple="$arch-unknown-linux-musl"
mirror="${LUNA_ALPINE_MIRROR:-https://dl-cdn.alpinelinux.org/alpine/edge}"
bundle="$root/lib/luna/targets/$triple"
rtdir="$root/lib/clang/$clang_major/lib/$triple"
cache="$root/.downloads/alpine/$arch"

test -f "$bundle/.complete" && exit 0
echo "== target bundle $triple (Alpine edge) =="

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$cache"

# The index is always downloaded when (re)generating: edge deletes old versions.
for repo in main community; do
    curl -fsSL "$mirror/$repo/$arch/APKINDEX.tar.gz" | tar -xzO APKINDEX > "$work/APKINDEX.$repo"
done

# fetch <package> -> extracts into $work/pkg/<package>/
fetch() {
    for repo in main community; do
        version="$(awk -v p="$1" '/^P:/ { m = (substr($0, 3) == p) } m && /^V:/ { print substr($0, 3); exit }' \
            "$work/APKINDEX.$repo")"
        test -n "$version" || continue
        apk="$cache/$1-$version.apk"
        test -f "$apk" || curl -fsSL -o "$apk" "$mirror/$repo/$arch/$1-$version.apk"
        mkdir -p "$work/pkg/$1"
        tar -xzf "$apk" -C "$work/pkg/$1" 2>/dev/null
        echo "$1 $version" >> "$work/packages"
        return 0
    done
    echo "!! package not found for $arch: $1" >&2
    exit 1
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

# compiler-rt: builtins and crtbegin/crtend, with the per-target names
# Clang's driver looks for (lib/<triple>/libclang_rt.builtins.a, ...).
rt_src="$(find "$work/pkg/compiler-rt" -name 'libclang_rt.builtins*.a' | head -n1)"
test -n "$rt_src" || { echo "!! compiler-rt without builtins" >&2; exit 1; }
rt_src_dir="$(dirname "$rt_src")"
cp "$rt_src" "$rtdir/libclang_rt.builtins.a"
for crt in crtbegin crtend; do
    f="$(find "$rt_src_dir" -name "clang_rt.$crt*.o" | head -n1)"
    test -n "$f" && cp "$f" "$rtdir/clang_rt.$crt.o"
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
touch "$bundle/.complete"
echo "   done: $(tr '\n' ' ' < "$bundle/.packages")"
