# Luna's everyday commands. `just` lists them. The work is done by xmake
# (the build) and tests/run.sh (the tests): just is a convenience, never
# required (xmake smoke and xmake bootstrap stay the reference).

[private]
default:
    @just --list

# Build ./luna (gen 0 in docker the first time); quiet unless it fails
[group('build')]
build:
    @printf '\033[0;33mⴵ \033[1;33mBuilding luna...\033[0m\n'
    @out="$(xmake 2>&1)" || { printf '%s\n' "$out"; exit 1; }

# Rebuild luna with itself (gen 2 == gen 3), then the quick tests with gen 3
[group('build')]
bootstrap:
    xmake bootstrap

# Install a target bundle: aarch64, riscv64…
[group('build')]
bundle arch:
    xmake bundle {{arch}}

# Run suites, suites:items or a profile (default quick); `just test --list`
[group('test')]
test *selection: build
    @sh tests/run.sh {{selection}}

# Only the tests the current changes affect (since `ref`)
[group('test')]
test-changed ref="HEAD": build
    @sh tests/run.sh --changed {{ref}}

# Some @std modules, with luna test and as linux/amd64 binaries: just std yaml html
[group('test')]
std +modules: build
    @sh tests/run.sh std:{{replace(modules, " ", ",")}}

# Some @std modules as linux/arm64 and linux/rv64 binaries (qemu)
[group('test')]
cross +modules: build
    @sh tests/run.sh cross:{{replace(modules, " ", ",")}}

# One test file with luna test, as fast as it gets: just file tests/std/yaml_test.lua
[group('test')]
file +paths: build
    env -i ./luna test {{paths}}

# Every suite, cross included (what xmake smoke runs)
[group('test')]
test-all: build
    @sh tests/run.sh all

# What a checkpoint needs: every suite, then the self-hosting fixed point
[group('check')]
check: test-all bootstrap

# Delete the tests' build cache and logs (build/tests/)
[group('check')]
clean-tests:
    rm -rf build/tests
