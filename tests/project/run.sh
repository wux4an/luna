#!/bin/sh
# Tests of projects (Luna.toml, luna init, project builds), with an empty
# environment.
# Usage: xmake smoke   (or sh tests/project/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

if env -i "$luna" test tests/project/unit; then
    echo; echo "all project tests passed"
else
    echo; echo "project test(s) failed"; exit 1
fi
