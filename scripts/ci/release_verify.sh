#!/bin/sh
# scripts/ci/release_verify.sh <assets dir> <version> <name> <platform> <sha> <extract dir> [build]: checks the
# release's archive of <platform> (linux-amd64, macos-arm64, windows-amd64...) against SHA256SUMS, unpacks it in
# <extract dir> and uses it from another directory, as a person who downloaded it would: `luna version` says
# exactly what the release is, and a program runs (and with `build`, is built and runs). Runs on Linux, macOS and
# Windows (Git's bash).
set -eu
assets="$1"; version="$2"; name="$3"; platform="$4"; sha="$5"; dest="$6"; build="${7:-}"
case "$platform" in
    windows-*) ext=zip exe=luna.exe out=hello.exe ;;
    *) ext=tar.gz exe=luna out=hello ;;
esac
archive="luna-$version-$platform.$ext"
if command -v sha256sum >/dev/null 2>&1; then sum="sha256sum -c -"; else sum="shasum -a 256 -c -"; fi
(cd "$assets" && grep " $archive\$" SHA256SUMS | $sum)
mkdir -p "$dest"
if [ "$ext" = zip ]; then
    if command -v unzip >/dev/null 2>&1; then
        unzip -q "$assets/$archive" -d "$dest"
    else
        powershell -NoProfile -Command "Expand-Archive -LiteralPath '$(cygpath -w "$assets/$archive")' -DestinationPath '$(cygpath -w "$dest")'"
    fi
else
    tar -C "$dest" -xzf "$assets/$archive"
fi
luna="$dest/luna-$version-$platform/$exe"
[ -f "$luna" ] || { echo "release_verify: $archive has no $exe" >&2; exit 1; }
work="$(mktemp -d)"
cd "$work"
want="luna $version${name:+ $name} ($(echo "$sha" | cut -c1-7))"
got="$("$luna" version | tr -d '\r')"
echo "luna version: $got"
[ "$got" = "$want" ] || { echo "release_verify: wanted '$want'" >&2; exit 1; }
"$luna" version --verbose
"$luna" version --verbose | tr -d '\r' | grep -Eq '^channel: +-$' || { echo "release_verify: the channel is not empty" >&2; exit 1; }
printf 'print("hello from " .. _VERSION)\n' > hello.lua
[ "$("$luna" run hello.lua | tr -d '\r')" = "hello from Lua 5.1" ]
if [ -n "$build" ]; then
    "$luna" build hello.lua -o "$out"
    [ "$(./"$out" | tr -d '\r')" = "hello from Lua 5.1" ]
fi
echo "release_verify: $archive ok"
