# Spec: `@std.yaml`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-yaml`).

## Objective

YAML for the files people write by hand: CI pipelines, compose files,
Kubernetes manifests, front matter, configuration. Decoding with YAML
1.2's types (no `no` → false surprises), anchors and merges, several
documents per file; encoding that is deterministic and readable.

## API

```lua
local yaml = require("@std.yaml")

local config = assert(yaml.decode([[
defaults: &defaults
  retries: 3
  timeout: 1.5
service:
  <<: *defaults
  name: api
  enabled: yes        # a string in YAML 1.2
]]))
print(config.service.retries, config.service.enabled)   --> 3 yes

local docs = assert(yaml.decode_all(manifests))         -- every "---" document
print(yaml.encode({name = "luna", tags = {"lua", "c"}}))
--> name: luna
--> tags:
--> - lua
--> - c
```

| Function | Result |
|---|---|
| `yaml.decode(text, opts?)` | The first document's value, or `nil, message, "invalid"` with line and column |
| `yaml.decode_all(text, opts?)` | A list with every document |
| `yaml.encode(value, opts?)` | Block-style YAML (`opts.indent`, default 2) |
| `yaml.encode_all(list, opts?)` | Documents separated by `---` |
| `yaml.null` | The value of `null`/`~`/empty, in collections and as a whole document |

### Types (YAML 1.2 Core Schema)

| YAML | Lua |
|---|---|
| `null`, `Null`, `NULL`, `~`, empty | `yaml.null` (a sentinel, so keys and list positions are kept) |
| `true`/`false` (and capitalized forms) | booleans; `yes`, `no`, `on`, `off` are strings |
| integers: decimal, `0o` octal, `0x` hex | numbers; beyond ±2^53, `@std.int64` values |
| floats, `.inf`, `-.inf`, `.nan` | numbers |
| everything else | strings |
| sequences | lists, marked with `yaml.array` so empty ones encode as `[]` |
| mappings | tables (non-string keys keep their type: `1: a` → `[1] = "a"`) |

Explicit tags `!!str`, `!!int`, `!!float`, `!!bool`, `!!null`, `!!seq`,
`!!map`, `!!binary` (base64 → bytes) are honored; other tags are
`invalid` unless `opts.tags[tag]` gives a function that converts the
value.

### Anchors, aliases and merges

- `&anchor` / `*alias`: the alias is the **same** Lua table (no copy), so
  "billion laughs" documents cost nothing and shared structure stays
  shared.
- `<<:` merge keys (YAML 1.1, used everywhere: compose files, CI) are
  applied: the mapping gets the merged keys it does not define.

### Encoding

- Keys sorted (numbers, then strings), so output diffs cleanly; strings
  quoted only when needed (they would read back as another type, or
  contain special characters); multi-line strings as `|` blocks.
- Cycles raise; functions, threads and other userdata raise; int64 are
  written exactly.

## Behavior

- Errors from libyaml keep their line and column; documents nested deeper
  than 1000 levels are `invalid` (stack safety).
- `decode` of an empty document gives `yaml.null`.

## Technical design

Mixed module over **libyaml** 0.2.5 (MIT), fetched through
`scripts/deps.lock`. libyaml implements YAML 1.1; luna uses its event
parser and emitter only and resolves scalars itself with the 1.2 Core
Schema. The native core turns parser events into Lua values (anchors in a
table by name) and Lua values into emitter events.

## Testing strategy

`tests/std/yaml_test.lua`: the Core Schema table above value by value
(and the 1.1 forms that stay strings); the YAML test suite's valid cases
that libyaml supports (a selection, adapted: input and expected value)
and its invalid cases with positions; anchors (identity of the shared
table), merges (including lists of merges and overrides), tags,
multi-document streams, int64; encode round trips of random values and
of every type; real files (a GitHub Actions workflow, a compose file).
Runs as a binary on the three targets.

## Success criteria

1. `decode(encode(x))` equals `x` for any value made of supported types.
2. YAML 1.2 Core Schema resolution: `yes`, `no`, `on`, `off`, `0777`
   (decimal 777) behave as YAML 1.2 says.

## Decisions

1. libyaml for parsing and emitting, luna for typing (map review): the
   types are YAML 1.2's even though libyaml follows 1.1.
2. Merge keys are supported although they are YAML 1.1: real files use
   them.
3. Aliases share tables instead of copying them (safe against expansion
   attacks, faithful to the document).
4. `yaml.null` and `yaml.array` are YAML's own markers (as `json.null`
   and `json.array` are JSON's): no dependency between the two modules.
5. libyaml is fetched, never patched: its `api.c` is installed as
   `api.inc` and compiled by `src/std/yaml/libyaml_api.c`, which defines
   the version macros its configure script writes in `config.h` (the
   other sources need no configuration and are compiled as they are).
   `loader.c` and `dumper.c` (libyaml's document API) are not used.
6. `decode` reads the first document and stops: what follows it is not
   parsed (errors there are not reported). `decode_all` reads the whole
   stream.
7. Duplicate keys are `invalid`, with the key's position, also when the
   same node (an alias) is used as two keys; NaN keys are `invalid`.
8. Integers beyond int64's range are floats (rounded correctly by
   `strtod`; octal ones accumulated). `!!float` turns any integer into a
   float.
9. Tags: libyaml resolves `%TAG` handles; YAML's own tags are named
   `!!x` and others by their full tag (`!point`,
   `tag:example.com,2000:app/foo`). A value with another tag goes to
   `opts.tags[tag]`, then `!!binary` (base64, whitespace ignored), else
   it is `unknown tag !x` (`invalid`). `!` (non-specific) is a string.
   An error raised by an `opts.tags` function propagates. An anchor on a
   tagged collection names the converted value (inside the collection,
   an alias to it sees the table being built).
10. `<<` is a merge key when it is a plain scalar without a tag, or
    tagged `!!merge`; a quoted `"<<"` is an ordinary key. Merges are
    applied when the mapping ends, so the mapping's own keys win
    wherever they are written.
11. `yaml.null` is a userdata (`newproxy`): it cannot be changed or
    iterated by mistake, and `tostring` gives `yaml.null`.
12. The YAML test suite is fetched at `data-2022-01-17` into
    `build/testdata/`. The test runs every case (any tag keeps its
    value) except those named in it, grouped by reason: 51 valid
    documents libyaml 0.2.5 rejects, 16 invalid ones it accepts, 5 its
    scanner reads differently (`?x` in flow collections, trailing
    spaces in block scalars, `:` in anchors), and one duplicate key by
    decision 7.
13. Size: a binary that decodes YAML is about 375 KB (with
    `@std.encoding` for `!!binary` and `@std.int64`).
14. Encoding uses libyaml's emitter with unlimited width (long strings
    are never folded), UTF-8 output and `opts.indent` (2–9, default 2).
    Sequences inside mappings are not indented (`tags:` then `- lua`):
    libyaml's style, as in Kubernetes manifests; both forms read the
    same.
15. Quoting: a string is double-quoted when it would read back as
    another type (YAML 1.2), is a YAML 1.1 boolean word (`y`, `n`, `yes`,
    `no`, `on`, `off`, any case), is `<<` or empty, or starts like a
    number (`1.2.3`, `1_000`, `1:20` are numbers to YAML 1.1 readers).
    Other strings are plain when libyaml allows it, else single-quoted;
    text with line breaks is a `|` block when it can be (libyaml falls
    back to double quotes for trailing spaces or control characters).
16. Bytes that are not valid UTF-8 are written as `!!binary` (base64),
    which `decode` turns back into the same bytes.
17. Numbers: integers below 10^15 in decimal, others in the shortest
    `%.15g`–`%.17g` form that reads back exactly; `.inf`, `-.inf`,
    `.nan`. int64 values are written exactly (an unsigned one above
    int64's range reads back as a float).
18. Tables: a sequence when marked with `yaml.array` (its `#` items) or
    when its keys are exactly 1..n; an empty unmarked table is `{}`.
    Keys are sorted: null, numbers, int64, strings (bytewise), booleans;
    a table or function key raises. A table met twice is written twice
    (no anchors); a cycle raises, as do functions, threads, other
    userdata and nesting deeper than 1000. Errors point at the caller of
    `encode`.
19. `encode_all` writes each document after `---`; an empty list gives
    an empty string.
