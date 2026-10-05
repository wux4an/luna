# Spec: `@std.regex`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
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
print(regex.escape("1+1=2"))                         --> "1\+1=2"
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
`files` renames, as for expat. Only binaries that require `@std.regex`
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
