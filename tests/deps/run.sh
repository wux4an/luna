#!/bin/sh
# Tests of dependencies (luna add, Luna.lock, tidy; internals/specs/dependencies.md),
# with an empty environment: the unit tests of the pure parts, and the end to
# end ones against local servers that play github.com.
# Usage: xmake smoke deps   (or sh tests/deps/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT
cd "$root"
. "$root/tests/lib/env.sh"
targets="$(tests_in tests/deps/unit tests/deps/e2e)"
[ -n "$targets" ] || { echo "no deps test asked for"; exit 0; }

if env -i LUNA_CACHE_DIR="$cache" "$luna" test --timeout 300 $targets; then
    echo; echo "all deps tests passed"
else
    echo; echo "deps test(s) failed"; exit 1
fi
