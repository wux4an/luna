# Sourced by the suites' scripts (`. "$root/tests/lib/env.sh"`), internals/specs/test-selection.md.
#
# The tests run luna with an empty environment (`env -i`), on purpose. The driver (tests/run.lua)
# asks for two things that must still get through: LUNA_REACH (where the processes record what
# they use) and LUNA_TEST_JOBS (a cap on the files `luna test` runs at once). `env -i` here keeps
# those and nothing else of the host's.
#
# The items a script was asked to run are its arguments (repository paths of test files and
# scripts); none means all of them, as when it is run by hand.
env() {
    if [ "${1:-}" = "-i" ]; then
        shift
        # (Windows runs nothing without SYSTEMROOT, and its temporary files are in TEMP: Linux has none of the three)
        command env -i ${LUNA_REACH:+LUNA_REACH="$LUNA_REACH"} ${LUNA_TEST_JOBS:+LUNA_TEST_JOBS="$LUNA_TEST_JOBS"} \
            ${SYSTEMROOT:+SYSTEMROOT="$SYSTEMROOT"} ${TEMP:+TEMP="$TEMP"} ${TMP:+TMP="$TMP"} "$@"
    else
        command env "$@"
    fi
}

ITEMS=" $* "

# wanted <id>: was this item asked for (or none in particular)?
wanted() {
    [ "$ITEMS" = "  " ] && return 0
    case "$ITEMS" in *" $1 "*) return 0 ;; esac
    return 1
}

# tests_in <dir>...: the test files asked for under those directories, or the directories themselves
# when nothing was asked. Prints nothing when items were asked for and none is there.
tests_in() {
    if [ "$ITEMS" = "  " ]; then echo "$@"; return; fi
    for item in $ITEMS; do
        for dir in "$@"; do
            case "$item" in "$dir"/*.lua) echo "$item" ;; esac
        done
    done
}

# run_item <script>: runs a script of the suite as an item of its own, recording what it uses apart
# (in a directory named as tests/lib/suites.lua's `key` does: `%` as `%25`, `/` as `%2F`).
run_item() {
    script="$1"
    shift
    if [ -n "${LUNA_REACH:-}" ]; then
        LUNA_REACH="$LUNA_REACH/$(printf %s "$script" | sed 's/%/%25/g; s,/,%2F,g')" sh "$script" "$@"
    else
        sh "$script" "$@"
    fi
}

# physical_dir <dir>: the directory's real path as luna prints paths (macOS's /var is /private/var; on Windows, C:/Users/...
# and not MSYS's /tmp/...).
physical_dir() {
    _dir="$(cd "$1" && pwd -P)"
    if command -v cygpath >/dev/null 2>&1; then cygpath -m "$_dir"; else printf '%s\n' "$_dir"; fi
}
