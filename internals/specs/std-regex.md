# Spec: `@std.regex`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-regex`, decisions 1 and 6).

## Objective

Perl-compatible regular expressions — what every other language has and
Lua patterns cannot do (alternation, groups with quantifiers,
lookarounds, Unicode classes, named groups) — fast, UTF-8 aware, and
safe against runaway backtracking.

## API

```lua
local regex = require("@std.regex")

local re = assert(regex.compile([[(?<user>\w+)@(?<host>[\w.]+)]]))
local m = re:match("mail: ana@example.org")
print(m[0], m.user, m.host, m.start, m.stop)        --> ana@example.org ana example.org 7 21
for m in re:gmatch(text) do print(m.user) end
print(re:gsub(text, "${user} at ${host}"))
print(regex.compile("\\s*,\\s*"):split("a , b,c"))  --> {"a", "b", "c"}
print(regex.escape("1+1=2"))                         --> "1\+1\=2"
```

| Function | Result |
|---|---|
| `regex.compile(pattern, opts?)` | A regex, or `nil, message, "invalid"` (with the offset) |
| `re:match(s, init?)` | A match (`[0]` the whole match, `[1..n]` groups, named groups by name, `start`/`stop` byte positions) or `nil` |
| `re:test(s, init?)` | Whether it matches |
| `re:gmatch(s)` | Iterator over matches |
| `re:gsub(s, repl, n?)` | Replacement: a string (`$1`, `${name}`, `$$`), a table (keyed by the whole match) or a function (receives the match); returns the string and the count |
| `re:split(s, n?)` | Pieces between matches |
| `regex.escape(s)` | A pattern matching `s` literally |
| `regex.match(pattern, s)` (and `test`, `gsub`, `split`) | One-shot forms (compiled patterns are cached) |

Options: `caseless`, `multiline`, `dotall`, `extended`, `ucp` (Unicode
properties for `\w`, `\d`…), `anchored`, `jit` (default true),
`match_limit`.

## Behavior

- Patterns and subjects are UTF-8 (PCRE2's UTF mode); invalid UTF-8 in a
  subject is `nil, message, "invalid"` from the matching functions.
- Positions are byte offsets (1-based, as Lua's).
- A match that exceeds the backtracking or depth limit returns
  `nil, message, "limit"` instead of hanging.
- Unmatched optional groups are `false` (not `nil`, so positions stay).

## Technical design

Mixed module over **PCRE2 10.49** (BSD), fetched through
`scripts/deps.lock`, 8-bit library with JIT. Its configuration
(`config.h`, `pcre2.h` from `pcre2.h.generic`, the default character
tables) is the repository's, installed by the lock's `overlay` and
`files` renames, as for expat; its defines and source list are the
module's `build.conf` (internals/specs/std-conventions.md, "Build manifest"). Only binaries that require `@std.regex`
link PCRE2 (and its JIT).

## Testing strategy

`tests/std/regex_test.lua`: the API; named groups; every replacement
form; UTF-8 and `ucp`; options; compile errors with offsets; a
catastrophic pattern returning `limit` quickly; a selection of PCRE2's
own test input (`testdata/testinput1`) with its expected output. Runs as
a binary on the three targets (JIT on each).

## Success criteria

1. The selected PCRE2 test cases give PCRE2's expected matches, with and
   without the JIT.

## Decisions

1. JIT on by default (map review); `jit = false` per pattern.

### Taken during implementation

2. **`build.conf`.** PCRE2 needs defines (`HAVE_CONFIG_H`,
   `PCRE2_CODE_UNIT_WIDTH=8`), a nested include directory and a source
   list (its tree also holds programs, and sljit is `#include`d by
   `pcre2_jit_compile.c` through a relative path, so the tree keeps its
   layout). Instead of special cases in xmake, the bootstrap and
   `luna build`, every native module may now carry a manifest that the
   three read.
3. **Matches are built in C**: one table per match with the groups, the
   names and `start`/`stop`, from a match data block made once per
   pattern (with its match context and a JIT stack of 32 KB growing to
   1 MB). A named group called `start` or `stop` is reachable by its
   number only: the positions win.
4. **Successive matches follow Perl and PCRE2** (gmatch, gsub, split):
   after an empty match the next try is anchored at the same position
   and must not be empty, then the search moves one UTF-8 character.
   `gsub` with an empty-matching pattern gives the same result as Lua's
   `string.gsub`. The subject is checked for valid UTF-8 once per
   iteration, not once per match.
5. **`split` ignores empty matches** at the start, at the end and right
   after a match: they would only add empty pieces.
6. **Templates are parsed before matching**: `$n` (every digit), `${n}`,
   `${name}`, `$$`; a reference to a group that does not exist raises
   even when nothing matches.
7. **`escape` escapes every ASCII byte that is not a letter, digit or
   `_`** (PCRE2 reads any escaped non-alphanumeric as itself), so it is
   right in every mode, `extended` included.
8. **PCRE2's testoutput1** is read as pcre2test's own format; patterns
   with modifiers other than `i m s x g mark`, subjects with bytes
   outside ASCII (the file is for non-UTF mode) and patterns that name
   such bytes are left out by rule. The about 2100 subjects that remain
   agree with PCRE2, with and without the JIT, on the three targets.
9. A binary that uses `@std.regex` is about 940 KB: PCRE2 with its
   Unicode tables and the JIT.
