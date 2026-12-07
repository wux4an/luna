#!/bin/sh
# scripts/ci/release_verify.sh <assets dir> <version> <name> <arch> <sha> <extract dir> [build]: checks the release's
# tarball of <arch> against SHA256SUMS, unpacks it in <extract dir> and uses it from another directory, as a person
# who downloaded it would: `luna version` says exactly what the release is, and a program runs (and with `build`,
# is built and runs). Prints the path of the luna directory last.
set -eu
assets="$1"; version="$2"; name="$3"; arch="$4"; sha="$5"; dest="$6"; build="${7:-}"
tarball="luna-$version-linux-$arch.tar.gz"
(cd "$assets" && grep " $tarball\$" SHA256SUMS | sha256sum -c -)
mkdir -p "$dest"
tar -C "$dest" -xzf "$assets/$tarball"
luna="$dest/luna-$version-linux-$arch/luna"
work="$(mktemp -d)"
cd "$work"
want="luna $version${name:+ $name} ($(echo "$sha" | cut -c1-7))"
got="$("$luna" version)"
echo "luna version: $got"
[ "$got" = "$want" ] || { echo "release_verify: wanted '$want'" >&2; exit 1; }
"$luna" version --verbose
"$luna" version --verbose | grep -Eq '^channel: +-$' || { echo "release_verify: the channel is not empty" >&2; exit 1; }
printf 'print("hello from " .. _VERSION)\n' > hello.lua
[ "$("$luna" run hello.lua)" = "hello from Lua 5.1" ]
if [ -n "$build" ]; then
    "$luna" build hello.lua -o hello
    [ "$(./hello)" = "hello from Lua 5.1" ]
fi
echo "release_verify: $tarball ok"
