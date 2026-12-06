#!/bin/sh
# Tests of projects (Luna.toml, luna init, project builds), with an empty
# environment.
# Usage: xmake smoke   (or sh tests/project/run.sh). LUNA=<path> tests another binary.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
luna="${LUNA:-$root/luna}"
. "$root/tests/lib/env.sh"
cd "$root"

fails=0
unit="$(tests_in tests/project/unit)"
# shellcheck disable=SC2086 # the list of files is split on purpose
[ -z "$unit" ] || env -i "$luna" test $unit || fails=$((fails + 1))
echo
# init.sh and build.sh are items of their own: what they use is recorded apart
wanted tests/project/init.sh && { run_item tests/project/init.sh || fails=$((fails + 1)); }
echo
wanted tests/project/build.sh && { run_item tests/project/build.sh || fails=$((fails + 1)); }
echo
[ "$fails" -eq 0 ] && echo "all project tests passed" || { echo "project test(s) failed"; exit 1; }
