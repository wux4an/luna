# Plan: `@std` round 3 — toolbox

Map: [`std-3-toolbox.md`](../std-maps/std-3-toolbox.md). Specs:
[`std-tablex`](../../../docs/specs/std-tablex.md), [`std-iter`](../../../docs/specs/std-iter.md),
[`std-class`](../../../docs/specs/std-class.md), [`std-math`](../../../docs/specs/std-math.md),
[`std-pattern`](../../../docs/specs/std-pattern.md), [`std-collections`](../../../docs/specs/std-collections.md),
[`std-schema`](../../../docs/specs/std-schema.md), [`std-serialize`](../../../docs/specs/std-serialize.md),
[`std-datetime`](../../../docs/specs/std-datetime.md), [`std-peg`](../../../docs/specs/std-peg.md),
[`std-regex`](../../../docs/specs/std-regex.md), [`std-signal`](../../../docs/specs/std-signal.md),
[`std-tty`](../../../docs/specs/std-tty.md), [`std-log`](../../../docs/specs/std-log.md),
[`std-cli`](../../../docs/specs/std-cli.md), [`std-test-plus`](../../../docs/specs/std-test-plus.md),
[`std-bench`](../../../docs/specs/std-bench.md). Tasks: [`todo.md`](todo.md).

## Architecture decisions

1. **Lua first.** `tablex`, `iter`, `class`, `math`, `collections`,
   `schema`, `serialize`, `log`, `cli` and the `test`/`bench` additions
   are Lua; native code only for a library (LPeg, PCRE2, tzdata), the
   shared glob matcher, signals and the terminal.
2. **Third-party code through `scripts/deps.lock`**, never patched:
   LPeg 1.1.0 (its `re.lua` embedded in the core), PCRE2 10.49 (its
   configuration files from the repository, as expat's), IANA tzdata and
   tzcode (`zic` compiled with luna's own compiler at build time).
3. **One glob matcher** (`src/std/glob.h`, header-only like `errors.h`)
   for `@std.pattern`, `fs.glob` and `@std.embed`; it lands before
   `pattern` with `fs`'s and `embed`'s tests unchanged.
4. **Signals at safe points**: the C handler only records the signal
   and sets a Lua hook (as `lua.c`); `tty` restores the terminal through
   `signal`. luna's blocking calls retry on EINTR.
5. **Conformance suites fetched into `build/testdata/`** where they
   exist: LPeg's `test.lua`, PCRE2's `testinput1`/`testoutput1`, IANA's
   tz test data; deviations named in the tests with their reasons.
6. **luna on its own modules**: `Luna.toml` validation moves onto
   `schema` (its tests unchanged); luna's CLI moves onto `cli` later (the
   roadmap's CLI framework), not in this round.
7. **Pseudo-terminals for tests**: `tty` and `cli` tests drive a pty
   through a helper compiled with `luna cc` on the spot (nothing from the
   host), as `@std.process` tests do for programs that ignore SIGTERM.

## Order

tablex, iter, class, math → glob matcher, pattern → collections, schema
(+ `Luna.toml`), serialize → datetime → peg, regex → signal → tty → log,
cli → test additions, bench → docs.

## Checkpoints

After T6 (the Lua base and the matcher), T10 (datetime), T13 (signal),
T17 (all modules) and the final one (docs): `sh tests/run.sh all` and
`xmake bootstrap`.
