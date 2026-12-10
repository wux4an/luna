#!/bin/sh
# scripts/ci/release_install.sh <assets dir> <version> <name> <sha> <work dir>: what a person does with the website's
# installer (https://lunabox.org/install.sh; lunabox.netlify.app until the domain is attached), against the
# release's own assets. A local server plays the release page (LUNA_INSTALL_BASE): download/v<version>/ has the
# assets and SHA256SUMS, latest/download/ has SHA256SUMS. The installer is installed twice, by version and as the
# latest, each into a prefix of its own; luna version must be exactly the release's, and luna runs a script from
# another directory through bin/luna (a link into the prefix's versions/<version>/).
set -eu
assets="$1"; version="$2"; name="$3"; sha="$4"; work="$5"
url="${LUNA_INSTALLER_URL:-https://lunabox.netlify.app/install.sh}"
port=8765
site="$work/site"
mkdir -p "$site/download/v$version" "$site/latest/download" "$work/run"
cp "$assets"/luna-* "$assets/SHA256SUMS" "$site/download/v$version/"
cp "$assets/SHA256SUMS" "$site/latest/download/"
python3 -m http.server "$port" --bind 127.0.0.1 -d "$site" > "$work/server.log" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
n=0
until curl -fsS "http://127.0.0.1:$port/latest/download/SHA256SUMS" > /dev/null 2>&1; do
    n=$((n + 1)); [ "$n" -lt 50 ] || { echo "release_install: the local server did not start" >&2; cat "$work/server.log" >&2; exit 1; }
    sleep 0.2
done
curl -fsSL "$url" -o "$work/install.sh"
want="luna $version${name:+ $name} ($(echo "$sha" | cut -c1-7))"
printf 'print("hello from " .. _VERSION)\n' > "$work/run/hello.lua"
for mode in version latest; do
    prefix="$work/prefix-$mode"
    echo "== install.sh ($mode) into $prefix"
    if [ "$mode" = version ]; then
        LUNA_INSTALL_BASE="http://127.0.0.1:$port" sh "$work/install.sh" --prefix "$prefix" --version "$version"
    else
        LUNA_INSTALL_BASE="http://127.0.0.1:$port" sh "$work/install.sh" --prefix "$prefix"
    fi
    got="$("$prefix/bin/luna" version)"
    echo "installed: $got"
    [ "$got" = "$want" ] || { echo "release_install: wanted '$want'" >&2; exit 1; }
    (cd "$work/run" && [ "$("$prefix/bin/luna" run hello.lua)" = "hello from Lua 5.1" ])
done
echo "release_install: install.sh ok"
