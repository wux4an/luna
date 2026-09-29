#!/bin/sh
# Tests of projects (Luna.toml, luna init, project builds), with an empty
# environment.
# Usage: xmake smoke   (or sh tests/project/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
cd "$root"

fails=0
env -i "$luna" test tests/project/unit || fails=$((fails + 1))
echo
sh tests/project/init.sh || fails=$((fails + 1))
echo
sh tests/project/build.sh || fails=$((fails + 1))
echo
[ "$fails" -eq 0 ] && echo "all project tests passed" || { echo "project test(s) failed"; exit 1; }
