# Spec: `@std` round 3 — toolbox (capability map)

Status: **done**; module specs in `internals/specs/std-<name>.md`, plan in
[`plan.md`](../std-round-3/plan.md). Approved with the user on
2026-10-05 (decisions 4–9). Index: [`std-maps.md`](../../std-maps.md).

## Objective

The everyday tools every program reinvents in Lua: table and iterator
helpers, data structures, classes, validation, logging, the terminal,
command-line programs, real regular expressions and parsing, safe
serialization, math, and better testing. `cli` and `tty` are the base of
the CLI framework of the roadmap.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-tablex` | keys/values, map/filter/reduce, deep copy/equal, merge, slice, unique, group_by, partition, zip, flatten, stable sort_by | — | L |
| `std-iter` | Lazy iterators: range, map, filter, take, chain, zip, enumerate, chunks, windows, collect | — | L |
| `std-collections` | Set, OrderedMap, Deque, Heap, LRUCache, Counter, DefaultTable | std-tablex | L |
| `std-class` | Classes, inheritance, `super`, `is_instance`, properties | — | L |
| `std-schema` | Validation with paths in errors (`config.port: must be an integer`), nested tables, custom checks; luna's `Luna.toml` validation moves onto it | — | L |
| `std-math` | round, clamp, sign, gcd/lcm, lerp, isnan/isinf, statistics (mean, median, stdev, percentile) | — | L |
| `std-pattern` | Glob matching on strings (`*`, `**`, `?`, `[…]`, `{a,b}`) with the one matcher that `fs.glob` and `@std.embed` also use (decision 5) | — | M (shared C matcher) |
| `std-serialize` | Lua values to Lua source and back, safely (no code runs on load) | — | L |
| `std-peg` | LPeg: PEG grammars and the `re` syntax | — | N (LPeg) |
| `std-regex` | PCRE2: Perl-compatible regular expressions (match, find all, replace, split, named groups), JIT on | — | N (PCRE2) |
| `std-signal` | `signal.on(name, fn)`, `ignore`, `default`, `raise`: handlers run at safe points of the Lua program (a hook, as `lua.c` does for SIGINT), no event loop; round 4 adds delivery through `async` | — | M |
| `std-tty` | is_terminal, size and resize events, colors (16/256/truecolor, `NO_COLOR`), raw mode restored on exit and on signals, keys, cursor and screen, hyperlinks | std-signal | N |
| `std-log` | Structured logging: levels, fields, text or JSON, per-module loggers, colors | std-tty, std-time, std-json | L |
| `std-cli` | Arguments and subcommands with typed flags and generated help, prompts (input, password, confirm, select, multiselect), spinners, progress bars, tables | std-tty, std-fmt, std-schema | L |
| `std-test-plus` | `@std.test`: snapshots, spies/mocks, fake time, `skip`/`only`, setup/teardown hooks | std-serialize, std-time | L (extends `@std.test`) |
| `std-bench` | Benchmarks: warmup, iterations, ns/op, comparisons; `luna test --bench` | std-time, std-fmt | L |
| `std-datetime` | Calendar dates and times: parse/format, arithmetic (add months, differences, start of week), weekdays, ISO weeks, time zones (IANA tzdata) and conversions | std-time | M (tzdata) |

Build order: tablex, iter, class, math, pattern → collections, schema,
serialize → datetime → peg, regex → signal → tty → log, cli → test
additions, bench.

## Decisions (from the decision form)

1. Both **`peg` (LPeg, MIT)** and **`regex` (PCRE2, BSD)**, fetched through
   `scripts/deps.lock`.
2. `big` (arbitrary precision): not in this round (not selected).
3. `cli` is public and luna's own CLI will be rebuilt on it (the CLI
   framework of the roadmap).

4. A basic **`signal`** moves to this round (from round 4): `tty` must
   restore the terminal on Ctrl-C and SIGTERM and see SIGWINCH, and
   polling cannot do the first. Handlers run at safe points of the Lua
   program (a debug hook, as `lua.c` does for SIGINT); round 4 adds
   delivery through `async`.
5. **One glob matcher** in C for `pattern`, `fs.glob` and `@std.embed`
   (`*`, `?`, `[…]`, `**`, `{a,b}`): the same rules everywhere, so braces
   reach `fs.glob` and `embed` too. It replaces the two `fnmatch`-based
   ones.
6. **PCRE2's JIT is on** (`regex.compile(p, {jit = false})` turns it
   off); only binaries that require `@std.regex` pay its size.
7. **`datetime`** is added: calendar arithmetic, parsing and formatting,
   time zones. `@std.time` keeps clocks, durations and RFC 3339.
8. Dependency fixes from the review: `serialize` needs neither `fmt` nor
   the old `inspect` (folded into `fmt` in round 2); `schema` does not
   need `class`; `regex` does not need `utf8` (PCRE2 handles UTF-8).
9. `tablex.sort_by` is stable (`table.sort` is not), and `schema`
   replaces the hand-written validation of `Luna.toml`
   (`luna.cmd.lib.config`).

## Assumptions (to settle in the module specs)

1. `cli` validates flags with `schema`, so errors read the same in configs
   and on the command line.
2. Colors follow the standard switches: `NO_COLOR`, `FORCE_COLOR`, and
   none when the stream is not a terminal.
3. `datetime`'s zones: the system's `/usr/share/zoneinfo` when present,
   else an embedded copy of IANA's tzdata (pinned in scripts/deps.lock);
   how it is compiled and how much of it a binary carries is the spec's
   question.
