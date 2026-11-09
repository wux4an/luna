#!/bin/sh
# The test driver: runs suites by name, each with its time, and a summary.
# Every suite runs luna with an empty environment (env -i): what luna
# needs, it carries. See tests/README.md.
#
# Usage: sh tests/run.sh [options] [selection...]
#   selection   a suite (compiler tools run test watch build project luals lint fmt lsp
#               doc std cross), a suite with items (std:yaml,html  cross:yaml), or
#               a profile: quick (every suite but cross; the default) or all
#   --changed [ref]  the suites affected by the files changed since ref
#               (default HEAD), staged or not, and new files under tests/
#               and src/std/
#   --list      the suites and profiles
#   -n          print what would run, and run nothing
#   -v          print each suite's output as it runs (else it goes to
#               build/tests/logs/<suite>.log and only failures are shown)
#   LUNA=<path> tests another luna (xmake bootstrap passes gen 3)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

SUITES="compiler tools run test watch build project luals lint fmt lsp doc std cross"
QUICK="compiler tools run test watch build project luals lint fmt lsp doc std"
logs="$root/build/tests/logs"

if [ -t 1 ]; then
    bold="$(printf '\033[1m')" yellow="$(printf '\033[1;33m')" green="$(printf '\033[1;32m')"
    red="$(printf '\033[1;31m')" dim="$(printf '\033[2m')" reset="$(printf '\033[0m')"
else
    bold="" yellow="" green="" red="" dim="" reset=""
fi

describe() {
    case "$1" in
        compiler) echo "luna cc / c++: C, C++, assembly, multi-file, cross (tests/compiler/smoke.sh)" ;;
        tools) echo "drop-in tools, compiler-rt runtimes, --help (tests/compiler/tools.sh)" ;;
        run) echo "luna run, the std.x alias, @std.test output, @std.cc (tests/run/)" ;;
        test) echo "luna test (tests/test/)" ;;
        watch) echo "luna run --watch, luna test --watch (tests/watch/)" ;;
        build) echo "luna build: pipeline unit tests and integration (tests/build/)" ;;
        project) echo "Luna.toml, luna init, luna task, project builds, reproducibility (tests/project/)" ;;
        luals) echo "LuaLS as luna compiles and installs it (tests/luals/)" ;;
        lint) echo "error codes and luna lint (tests/lint/)" ;;
        fmt) echo "luna fmt (tests/fmt/)" ;;
        lsp) echo "luna lsp, driven by an LSP client (tests/lsp/)" ;;
        doc) echo "luna doc: the model, the outputs, doctests (tests/doc/)" ;;
        std) echo "@std modules with luna test, then as linux/amd64 binaries (tests/std/)" ;;
        cross) echo "@std modules as linux/arm64 and linux/rv64 binaries, under qemu" ;;
    esac
}

usage() {
    sed -n '5,17s/^# \{0,1\}//p' "$0"
}

list() {
    echo "${bold}suites${reset}"
    for suite in $SUITES; do printf '  %-9s %s\n' "$suite" "$(describe "$suite")"; done
    echo "${bold}profiles${reset}"
    printf '  %-9s %s\n' quick "every suite but cross (the default)" all "every suite"
    echo "${bold}items${reset}"
    echo "  std:<module,...> and cross:<module,...> run only those @std modules"
}

# The suites a changed path can affect (with items for @std modules).
affected() {
    case "$1" in
        docs/* | tasks/* | *.md | LICENSE | .gitignore | .luarc.json | .clangd) ;;
        src/std/std.c | src/std/std.h | src/std/errors.h | src/std/int64.h) echo std ;;
        src/std/*/*) module="${1#src/std/}"; echo "std:${module%%/*}" luals ;; # also LuaLS's library
        tests/std/*_test.lua | tests/std/*_data/* | tests/std/*_cases.lua)
            module="${1#tests/std/}"; echo "std:${module%%_*}" ;;
        tests/std/*) echo std ;;
        src/runtime/* | src/core/* | src/cmd/build/*) echo run build project std ;;
        src/cmd/lib/luals.lua) echo build luals lint lsp doc ;;
        src/cmd/diagnostics/* | src/cmd/explain/* | src/cmd/lint/*) echo build lint lsp ;;
        src/cmd/fmt/*) echo build fmt lsp ;;
        src/cmd/lsp/*) echo build lsp ;;
        src/cmd/doc/*) echo build doc ;;
        src/cmd/* | src/cmd/main.c) echo tools run test build project ;;
        src/cmd/test/*) echo test watch ;;
        src/cmd/run/*) echo run watch ;;
        src/project/*) echo project ;;
        src/backend/* | scripts/gen0/* | scripts/alpine.lock | scripts/target.sh | tests/compiler/*) echo compiler tools ;;
        tests/run/*) echo run ;;
        tests/test/*) echo test ;;
        tests/watch/*) echo watch ;;
        tests/build/*) echo build ;;
        tests/project/*) echo project ;;
        tests/luals/* | scripts/xmake/luals.lua) echo luals ;;
        src/luals/*) echo luals lint fmt lsp doc ;;
        tests/lint/*) echo lint ;;
        tests/fmt/*) echo fmt ;;
        tests/lsp/*) echo lsp ;;
        tests/doc/*) echo doc ;;
        *) echo quick ;; # the build, the driver, deps: anything
    esac
}

changed_paths() {
    ref="$1"
    {
        git diff --name-only "$ref" -- 2>/dev/null
        # new files count where new code appears: tests and @std modules
        git ls-files --others --exclude-standard -- tests src/std
    } | sort -u
}

# --- the selection: "suite" or "suite:item,item", merged per suite ---------

selected=""   # suites in order of SUITES, each "suite" or "suite:items"
add() {
    token="$1"
    case "$token" in
        quick) for s in $QUICK; do add "$s"; done; return ;;
        all) for s in $SUITES; do add "$s"; done; return ;;
    esac
    suite="${token%%:*}"
    items=""
    [ "$suite" != "$token" ] && items="$(echo "${token#*:}" | tr ',' ' ')"
    case " $SUITES " in *" $suite "*) ;; *) echo "tests/run.sh: unknown suite '$suite' (--list shows them)" >&2; exit 2 ;; esac
    case "$suite" in std | cross) ;; *) [ -n "$items" ] && { echo "tests/run.sh: '$suite' takes no items" >&2; exit 2; } ;; esac
    eval "current=\${sel_$suite-unset}"
    if [ "$current" = unset ]; then
        eval "sel_$suite=\"\$items\""
    elif [ -n "$current" ]; then
        if [ -z "$items" ]; then
            eval "sel_$suite=''"
        else
            for item in $items; do
                case " $current " in *" $item "*) ;; *) current="$current $item" ;; esac
            done
            eval "sel_$suite=\"\$current\""
        fi
    fi
}

verbose=0
dry=0
changed=""
use_changed=0
while [ $# -gt 0 ]; do
    case "$1" in
        -h | --help) usage; exit 0 ;;
        --list) list; exit 0 ;;
        -v) verbose=1 ;;
        -n) dry=1 ;;
        --changed)
            use_changed=1
            case "${2-}" in "" | -* ) changed=HEAD ;; *) changed="$2"; shift ;; esac
            # a suite name is not a ref
            case " $SUITES quick all " in *" $changed "*) set -- "$changed" "$@"; changed=HEAD ;; esac
            ;;
        -*) echo "tests/run.sh: unknown option $1" >&2; exit 2 ;;
        *) add "$1" ;;
    esac
    shift
done
if [ "$use_changed" -eq 1 ]; then
    paths="$(changed_paths "$changed")"
    [ -n "$paths" ] || { echo "no changes since $changed: nothing to test"; exit 0; }
    for path in $paths; do
        for token in $(affected "$path"); do add "$token"; done
    done
fi

for suite in $SUITES; do
    eval "items=\${sel_$suite-unset}"
    [ "$items" = unset ] && continue
    selected="$selected $suite"
done
if [ -z "$selected" ]; then
    if [ "$use_changed" -eq 1 ]; then echo "the changes affect no suite: nothing to test"; exit 0; fi
    add quick
    for suite in $QUICK; do selected="$selected $suite"; done
fi

# --- running ----------------------------------------------------------------

now_ms() { echo $(($(date +%s%N) / 1000000)); }

duration() {
    ms="$1"
    if [ "$ms" -ge 60000 ]; then
        printf '%dm %02ds' $((ms / 60000)) $((ms % 60000 / 1000))
    else
        printf '%d.%01d s' $((ms / 1000)) $((ms % 1000 / 100))
    fi
}

run_suite() {
    suite="$1"
    shift
    # shellcheck disable=SC2086 # module lists are split on purpose
    case "$suite" in
        compiler) sh tests/compiler/smoke.sh ;;
        tools) sh tests/compiler/tools.sh ;;
        run) sh tests/run/run.sh ;;
        test) sh tests/test/run.sh ;;
        watch) sh tests/watch/run.sh ;;
        build) sh tests/build/run.sh && sh tests/build/build.sh ;;
        project) sh tests/project/run.sh ;;
        luals) sh tests/luals/run.sh ;;
        lint) sh tests/lint/run.sh ;;
        fmt) sh tests/fmt/run.sh ;;
        lsp) sh tests/lsp/run.sh ;;
        doc) sh tests/doc/run.sh ;;
        std) LUNA_TEST_TARGETS=linux/amd64 sh tests/std/run.sh "$@" ;;
        cross) LUNA_TEST_TARGETS="linux/arm64 linux/rv64" sh tests/std/binaries.sh "$@" ;;
    esac
}

if [ "$dry" -eq 1 ]; then
    for suite in $selected; do
        eval "items=\$sel_$suite"
        echo "$suite${items:+:$(echo "$items" | tr ' ' ',')}"
    done
    exit 0
fi

[ -n "${LUNA:-}" ] && export LUNA
mkdir -p "$logs"
summary=""
failed=0
start_all="$(now_ms)"
for suite in $selected; do
    eval "items=\$sel_$suite"
    label="$suite"
    [ -n "$items" ] && label="$suite ($(echo "$items" | tr ' ' ','))"
    echo "${yellow}✿ $label${reset} ${dim}$(describe "$suite")${reset}"
    log="$logs/$suite.log"
    start="$(now_ms)"
    # shellcheck disable=SC2086 # module lists are split on purpose
    if [ "$verbose" -eq 1 ]; then
        run_suite "$suite" $items 2>&1 | tee "$log"
        status=$?
        # the pipeline's status is tee's: read the suite's from the log
        grep -qE '^(FAIL|.*test\(s\) failed|.*✗)' "$log" && status=1
    else
        run_suite "$suite" $items > "$log" 2>&1
        status=$?
    fi
    elapsed="$(duration $(($(now_ms) - start)))"
    if [ "$status" -eq 0 ]; then
        echo "${green}✔ $label${reset} in $elapsed"
        summary="$summary$(printf '  %s✔%s %-28s %s' "$green" "$reset" "$label" "$elapsed")
"
    else
        failed=$((failed + 1))
        echo "${red}✘ $label${reset} in $elapsed"
        if [ "$verbose" -eq 0 ]; then
            grep -nE -A4 '^FAIL|✗|^error|failed$' "$log" | head -60 | sed 's/^/    /'
            echo "    ${dim}full log: ${log#"$root"/}${reset}"
        fi
        summary="$summary$(printf '  %s✘%s %-28s %s' "$red" "$reset" "$label" "$elapsed")
"
    fi
done

count="$(echo $selected | wc -w)"
total="$(duration $(($(now_ms) - start_all)))"
echo
printf '%s' "$summary"
if [ "$failed" -eq 0 ]; then
    echo "${green}✔ $count suite(s) passed${reset} in $total"
else
    echo "${red}✘ $failed of $count suite(s) failed${reset} in $total"
    exit 1
fi
