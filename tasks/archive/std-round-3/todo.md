# Tasks: `@std` round 3

Plan: [`plan.md`](plan.md). Each task: failing test first, the affected
suites green (`just std <m>`, `just test-changed`) and a commit; tasks
that touch what is linked into luna also need `xmake bootstrap`. Every
`tests/std/*_test.lua` also runs as a binary on the three targets.

- [x] **T1: specs and plan**
  - Files: `internals/specs/std-{tablex,iter,class,math,pattern,collections,schema,serialize,datetime,peg,regex,signal,tty,log,cli,test-plus,bench}.md`, `tasks/`. (S)

- [x] **T2: `@std.tablex`**
  - Acceptance: every function; stable `sort_by`; deterministic `keys`; arguments unchanged.
  - Verify: `tests/std/tablex_test.lua`.
  - Files: `src/std/tablex/`, tests. (M)

- [x] **T3: `@std.iter`**
  - Acceptance: sources, lazy steps, consumers; laziness and single use.
  - Verify: `tests/std/iter_test.lua`.
  - Files: `src/std/iter/`, tests. (S)

- [x] **T4: `@std.class`**
  - Acceptance: inheritance, `super`, metamethods, mixins, properties; the LuaLS example without warnings.
  - Verify: `tests/std/class_test.lua`.
  - Files: `src/std/class/`, tests. (S)

- [x] **T5: `@std.math`**
  - Acceptance: rounding modes, gcd/lcm, statistics matching NumPy's defaults.
  - Verify: `tests/std/math_test.lua`.
  - Files: `src/std/math/`, tests. (S)

- [x] **T6: the shared glob matcher and `@std.pattern`**
  - Acceptance: `src/std/glob.h` used by `fs.glob`, `@std.embed` and `@std.pattern`; braces everywhere; fs and embed tests unchanged; a shared case table agrees in the three.
  - Verify: `tests/std/{pattern,fs,embed}_test.lua`, `tests/build/`; `xmake bootstrap`.
  - Files: `src/std/glob.h`, `src/std/{fs,embed,pattern}/`, tests. (M)

### Checkpoint 1
- [x] `sh tests/run.sh all` and `xmake bootstrap` green

- [x] **T7: `@std.collections`**
  - Acceptance: every type, insertion order, stated complexity.
  - Verify: `tests/std/collections_test.lua`.
  - Files: `src/std/collections/`, tests. (M)

- [x] **T8: `@std.schema` and `Luna.toml` on it**
  - Acceptance: every constructor, paths, all errors, defaults; `luna.project.config` rewritten with its tests unchanged.
  - Verify: `tests/std/schema_test.lua`, `tests/project/`.
  - Files: `src/std/schema/`, `src/project/config.lua`, tests. (M)

- [x] **T9: `@std.serialize`**
  - Acceptance: dump/load round trips; load never runs code.
  - Verify: `tests/std/serialize_test.lua`.
  - Files: `src/std/serialize/`, tests. (S)

- [x] **T10: `@std.datetime`**
  - Acceptance: tzdata and tzcode fetched, `zic` built with luna's compiler, TZif embedded; calendar arithmetic, DST rules, ISO weeks, parse/format, zones.
  - Verify: `tests/std/datetime_test.lua`; `xmake bootstrap`.
  - Files: `src/std/datetime/`, `scripts/deps.lock`, `scripts/xmake/`, tests. (L)

### Checkpoint 2
- [x] `sh tests/run.sh all` and `xmake bootstrap` green

- [x] **T11: `@std.peg`**
  - Acceptance: LPeg fetched; `re` embedded; LPeg's test suite passes.
  - Verify: `tests/std/peg_test.lua`; `xmake bootstrap`.
  - Files: `src/std/peg/`, `scripts/deps.lock`, tests. (M)

- [x] **T12: `@std.regex`**
  - Acceptance: PCRE2 fetched and configured; the API; limits; JIT on all three targets; PCRE2's selected test cases.
  - Verify: `tests/std/regex_test.lua`; `xmake bootstrap`.
  - Files: `src/std/regex/`, `scripts/deps.lock`, tests. (L)

- [x] **T13: `@std.signal`**
  - Acceptance: safe-point delivery, replacement, ignore/default, errors from handlers, a child sending SIGTERM.
  - Verify: `tests/std/signal_test.lua`; `xmake bootstrap`.
  - Files: `src/std/signal/`, tests. (M)

### Checkpoint 3
- [x] `sh tests/run.sh all` and `xmake bootstrap` green

- [x] **T14: `@std.tty`**
  - Acceptance: color policy, styles, key decoding, size and resize, raw mode restored after errors and signals (pty helper).
  - Verify: `tests/std/tty_test.lua`; `xmake bootstrap`.
  - Files: `src/std/tty/`, tests. (L)

- [x] **T15: `@std.log`**
  - Acceptance: levels, modules, both formats, environment, never failing on values.
  - Verify: `tests/std/log_test.lua`.
  - Files: `src/std/log/`, tests. (S)

- [x] **T16: `@std.cli`**
  - Acceptance: flags and arguments, commands, help and errors text, exit codes, prompts (pipe and pty), spinner and progress.
  - Verify: `tests/std/cli_test.lua`.
  - Files: `src/std/cli/`, tests. (L)

- [x] **T17: `@std.test` additions and `@std.bench`**
  - Acceptance: skip/todo/only, hooks, snapshots and `--update-snapshots`, spies, mocks, fake time; `luna test --bench`.
  - Verify: `tests/test/`, `tests/std/bench_test.lua`; `xmake bootstrap`.
  - Files: `src/std/test/`, `src/std/bench/`, `src/test/`, tests. (L)

### Checkpoint 4
- [x] `sh tests/run.sh all` and `xmake bootstrap` green

- [x] **T18: documentation**
  - Acceptance: AGENTS.md, README's `@std` table and status; specs marked implemented with their decisions; plan archived.
  - Files: `AGENTS.md`, `README.md`, `internals/specs/`, `tasks/`. (S)

### Final checkpoint
- [x] Every spec's success criteria met
- [x] `sh tests/run.sh all` and `xmake bootstrap` green
