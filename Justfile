# Luna's everyday commands. `just` lists them. The work is done by xmake
# (the build) and tests/run.lua (the tests): just is a convenience, never
# required. The same, and more, is `luna task` (Luna.toml): `luna task smoke`,
# `luna task bootstrap`, `luna task parity`; xmake stays the independent path.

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

# The tests the working tree's changes reach; or suites, suites:items or a profile; `just test --list`
[group('test')]
test *selection: build
    @./luna run tests/run.lua {{selection}}

# What the changes reach, and why, without running anything
[group('test')]
why: build
    @./luna run tests/run.lua --why

# The tests the changes since `ref` reach (a branch, HEAD~3)
[group('test')]
test-changed ref="HEAD": build
    @./luna run tests/run.lua --changed {{ref}}

# Every suite but cross: the end of a feature that touched C or the build (about 15 minutes)
[group('test')]
quick: build
    @./luna run tests/run.lua quick

# luna's documentation site (lib/luna/docs), which `just build` leaves out
[group('build')]
tour:
    xmake tour

# Some @std modules, with luna test and as linux/amd64 binaries: just std yaml html
[group('test')]
std +modules: build
    @./luna run tests/run.lua std:{{replace(modules, " ", ",")}}

# Some @std modules as linux/arm64 and linux/rv64 binaries (qemu)
[group('test')]
cross +modules: build
    @./luna run tests/run.lua cross:{{replace(modules, " ", ",")}}

# One test file with luna test, as fast as it gets: just file tests/std/yaml_test.lua
[group('test')]
file +paths: build
    env -i ./luna test {{paths}}

# Every suite, cross included (what xmake smoke runs)
[group('test')]
test-all: build
    @./luna run tests/run.lua all

# What a checkpoint needs: the documentation site, every suite, then the self-hosting fixed point
[group('check')]
check: tour test-all bootstrap

# Delete the tests' build cache and logs (build/tests/)
[group('check')]
clean-tests:
    rm -rf build/tests
