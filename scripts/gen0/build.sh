#!/bin/sh
# Runs INSIDE the scripts/gen0/Dockerfile container; `xmake` starts it on
# the host (see xmake.lua), with the repo mounted at the same absolute path.
#
#   1. Builds static LLD against Alpine's LLVM (only once).
#   2. Builds the host bundle and the gen 0 compiler (build/gen0/luna)
#      with xmake, and checks that it is static.
set -eu

root="$(pwd)"
jobs="${LUNA_JOBS:-2}"
llvm="$LUNA_LLVM_ROOT"
llvm_tag="$(awk '$1 == "llvm-tag" { print $2 }' scripts/alpine.lock)"
src="$root/.downloads/llvm-project-${llvm_tag#llvmorg-}"
# What luna takes from the LLVM clone: LLD's sources and, compiled unchanged
# into the backend (xmake.lua reads LUNA_LLVM_SRC), Clang's cc1_main/
# cc1as_main and the LLVM tools.
llvm_paths="lld cmake libunwind/include clang/tools/driver llvm/tools/llvm-ar llvm/tools/llvm-nm llvm/tools/llvm-objcopy llvm/tools/llvm-readobj"
export LUNA_LLVM_SRC="$src"
backend="$root/vendor/backend"

# --- 0. scripts/alpine.lock ---------------------------------------------------
# If it changed, everything derived from the previous image is regenerated:
# LLD and the headers, the host bundle, gen 0 and the target bundles (those
# of other architectures are reinstalled with `xmake bundle <arch>`).
lock_sum="$(sha256sum scripts/alpine.lock | cut -d' ' -f1)"
stamp="$root/build/alpine.lock.sha256"
if [ "$(cat "$stamp" 2>/dev/null)" != "$lock_sum" ]; then
    echo "== scripts/alpine.lock changed: regenerating gen 0 =="
    rm -rf "$backend" "$root/build/lld" "$root/build/gen0" "$root/build/xmake-gen0" \
           "$root/lib/clang" "$root/lib/luna"
    mkdir -p "$root/build"
    echo "$lock_sum" > "$stamp"
fi

# --- 1. LLD -------------------------------------------------------------------
# Only lld/, cmake/ and libunwind/include from the monorepo (sparse clone: a
# few MB instead of 159). Recipe based on Alpine's lld22 APKBUILD, but with
# static libs and only the components luna uses. The rest of $llvm_paths
# is compiled unchanged into the backend.
if [ ! -f "$backend/.complete" ] || [ ! -f "$backend/lib/liblldMachO.a" ]; then
    if [ ! -d "$src/lld" ]; then
        rm -rf "$src"
        git clone --quiet --depth 1 --filter=blob:none --sparse \
            --branch "$llvm_tag" https://github.com/llvm/llvm-project.git "$src"
        git -C "$src" sparse-checkout set $llvm_paths
    fi

    cmake -S "$src/lld" -B "$root/build/lld" -G Ninja -Wno-dev \
        -DCMAKE_BUILD_TYPE=Release \
        -DLLD_BUILT_STANDALONE=ON \
        -DLLVM_DIR="$llvm/lib/cmake/llvm" \
        -DBUILD_SHARED_LIBS=OFF \
        -DLLVM_INCLUDE_TESTS=OFF
    ninja -C "$root/build/lld" -j "$jobs" lldELF lldCommon lldCOFF lldMinGW lldMachO

    # The LLVM/Clang libs stay in the image (no need to duplicate ~2.5 GB on
    # disk); only LLD's libs and the headers come out here, so that clangd on
    # the host finds them too.
    rm -rf "$backend"
    mkdir -p "$backend/lib" "$backend/include"
    cp "$root/build/lld/lib/liblldELF.a" "$root/build/lld/lib/liblldCommon.a" "$root/build/lld/lib/liblldCOFF.a" "$root/build/lld/lib/liblldMinGW.a" "$root/build/lld/lib/liblldMachO.a" "$backend/lib/"
    cp -r "$llvm/include/." "$backend/include/"
    cp -r "$src/lld/include/lld" "$backend/include/"
    if [ -d "$root/build/lld/include/lld" ]; then
        cp -r "$root/build/lld/include/lld/." "$backend/include/lld/"
    fi
    touch "$backend/.complete"
fi

# A clone made before a path was needed gets it now.
for dir in $llvm_paths; do
    [ -d "$src/$dir" ] || git -C "$src" sparse-checkout add "$dir"
done

# --- 2. gen 0 compiler --------------------------------------------------------
# Only the bootstrap compiler (build/gen0/luna): this same compiler builds
# the full luna outside the container. An xmake config separate from the
# host's: avoids reusing a toolchain detected outside the container.
export XMAKE_CONFIGDIR="$root/build/xmake-gen0"
xmake f -y -m release
xmake build -y -j "$jobs" luna_gen0

# Static = no PT_INTERP (dynamic loader) and no NEEDED entries.
gen0="build/gen0/luna"
if readelf -lW "$gen0" | grep -q INTERP || readelf -dW "$gen0" | grep -q NEEDED; then
    echo "!! $gen0 has dynamic dependencies:" >&2
    readelf -dW "$gen0" | grep NEEDED >&2 || true
    exit 1
fi
echo "✅ $gen0 is static (musl, no dynamic loader, no .so)"
