# Spec: `@std` round 3 — toolbox (capability map)

Status: **draft** (map under review; module specs not written yet). Index:
[`std-maps.md`](std-maps.md).

## Objective

The everyday tools every program reinvents in Lua: table and iterator
helpers, data structures, classes, validation, logging, the terminal,
command-line programs, real regular expressions and parsing, safe
serialization, math, and better testing. `cli` and `tty` are the base of
the CLI framework of the roadmap.

## Capability map

| id | Responsibility | Depends on | Kind |
|---|---|---|---|
| `std-tablex` | keys/values, map/filter/reduce, deep copy/equal, merge, slice, unique, group_by, partition, zip, flatten, sort_by | — | L |
| `std-iter` | Lazy iterators: range, map, filter, take, chain, zip, enumerate, chunks, windows, collect | — | L |
| `std-collections` | Set, OrderedMap, Deque, Heap, LRUCache, Counter, DefaultTable | std-tablex | L |
| `std-class` | Classes, inheritance, `super`, `is_instance`, properties | — | L |
| `std-schema` | Validation with paths in errors (`config.port: must be an integer`), nested tables, custom checks | std-class | L |
| `std-math` | round, clamp, sign, gcd/lcm, lerp, isnan/isinf, statistics (mean, median, stdev, percentile) | — | L |
| `std-pattern` | Glob matching on strings (`*`, `**`, `?`, `[…]`, `{a,b}`), the same rules as `fs.glob` | — | L |
| `std-serialize` | Lua values to Lua source and back, safely (no code runs on load) | std-inspect | L |
| `std-peg` | LPeg: PEG grammars and the `re` syntax | — | N (LPeg) |
| `std-regex` | PCRE2: Perl-compatible regular expressions (match, find all, replace, split, named groups) | std-utf8 | N (PCRE2) |
| `std-tty` | is_terminal, size and resize events, colors (16/256/truecolor, `NO_COLOR`), raw mode, keys, cursor and screen, hyperlinks | std-signal (resize) | N |
| `std-log` | Structured logging: levels, fields, text or JSON, per-module loggers, colors | std-tty, std-time, std-json | L |
| `std-cli` | Arguments and subcommands with typed flags and generated help, prompts (input, password, confirm, select, multiselect), spinners, progress bars, tables | std-tty, std-fmt, std-schema | L |
| `std-test-plus` | `@std.test`: snapshots, spies/mocks, fake time, `skip`/`only`, setup/teardown hooks | std-serialize, std-time | L (extends `@std.test`) |
| `std-bench` | Benchmarks: warmup, iterations, ns/op, comparisons; `luna test --bench` | std-time, std-fmt | L |

Build order: tablex, iter, class, math, pattern → collections, schema,
serialize → peg, regex → tty → log, cli → test additions, bench.

## Decisions (from the decision form)

1. Both **`peg` (LPeg, MIT)** and **`regex` (PCRE2, BSD)**, fetched through
   `scripts/deps.lock`.
2. `big` (arbitrary precision): not in this round (not selected).
3. `cli` is public and luna's own CLI will be rebuilt on it (the CLI
   framework of the roadmap).

## Assumptions (to settle in the module specs)

1. `tty` handles `SIGWINCH` through `@std.signal`, which lands in round 4
   with the event loop; until then resize is polled. If that ordering is
   awkward, `signal` moves to this round.
2. `cli` validates flags with `schema`, so errors read the same in configs
   and on the command line.
3. Colors follow the standard switches: `NO_COLOR`, `FORCE_COLOR`, and
   none when the stream is not a terminal.
