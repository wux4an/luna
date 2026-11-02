# Spec: `@std.pattern` and the shared glob matcher

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-pattern`, decision 5).

## Objective

Glob patterns on strings (`*.lua`, `src/**/*.{c,h}`) with exactly the
rules `fs.glob` and `@std.embed` use for paths — one matcher in C for all
three, so a pattern means the same everywhere and braces work in all of
them.

## API

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.{c,h}", "src/std/fs/native.c")   --> true
local tests = pattern.compile("tests/**/*_test.lua")
for _, f in ipairs(files) do if tests:match(f) then … end end
pattern.filter(names, "*.md")
pattern.escape("a*b?")                                    --> "a\*b\?"
```

| Function | Result |
|---|---|
| `pattern.match(glob, s, opts?)` | Whether `s` matches |
| `pattern.compile(glob, opts?)` | A matcher (`:match(s)`), or `nil, message, "invalid"` |
| `pattern.filter(list, glob, opts?)` | The matching strings, in order |
| `pattern.escape(s)` | A glob that matches `s` literally |

Options: `hidden` (wildcards match a leading `.`; default false, as in
shells), `case = false` (case-insensitive ASCII).

### Syntax (all three users)

| Syntax | Matches |
|---|---|
| `*` | Any characters except `/` |
| `?` | One character (one UTF-8 character) except `/` |
| `[abc]`, `[a-z]`, `[!a]`, `[^a]` | One character in (or not in) the set |
| `**` | As a whole component: zero or more components (`a/**/b`, `**/x`, `a/**`) |
| `{a,b,c}` | Any of the alternatives (nested braces allowed, may contain `/`) |
| `\x` | `x` literally |

## Behavior

- `/` separates components; `*`, `?` and sets never match it.
- A component starting with `.` is matched only by a pattern component
  starting with `.` unless `hidden` (the rule `fs.glob` has today).
- `fs.glob` and `embed.files` gain braces and the same error messages for
  invalid patterns (unclosed `[` or `{`); everything they accept today
  keeps its meaning (their tests stay unchanged).

## Technical design

One matcher, `src/std/glob.h`, header-only like `errors.h` (each module
that needs it gets its own static copy: `fs`, `embed` and `pattern`
link side by side). It compiles a pattern into components, expands
braces, and matches with backtracking bounded by the pattern's size (no
exponential blowup on `*a*a*a*…`). `fs.glob` and `@std.embed`'s matcher
(`src/std/embed/match.c`) replace their `fnmatch` calls with it;
`luna build` keeps finding embeds the same way. `@std.pattern` is a
mixed module (Lua API over a small core).

## Testing strategy

`tests/std/pattern_test.lua`: every syntax element, dotfiles, `**` in
every position, nested braces, escapes, UTF-8 `?`, invalid patterns,
a pathological pattern in linear time; the fs and embed test suites stay
unchanged and gain brace cases. Runs as a binary on the three targets.

## Success criteria

1. `fs.glob`, `embed.files` and `pattern.match` agree on a shared table
   of (pattern, path, expected) cases.

## Decisions

1. One header-only matcher instead of `fnmatch` (musl's has no braces,
   and three implementations would drift).
2. Braces are expanded before matching (at most 1024 alternatives; more
   is an invalid pattern): an alternative may contain `/`, and
   `{,x}` gives an empty alternative. A brace group without a comma
   (`{a}`) is just its content.
3. Components are matched with one backtracking point per `*` (O(pattern
   × name)); whole paths with `**` use a memo table (O(components²)). A
   pathological pattern on a 500-character string takes microseconds.
4. `[...]` members and `?` are UTF-8 characters (an invalid byte is one
   character); ranges compare code points; `case = false` folds ASCII
   only. A `/` inside a set is an error (sets match one character of a
   component).
5. `**` must be a whole component (`a**` is an error, as in fs.glob
   before); with the leading-dot rule it does not enter hidden
   directories.
6. `fs.glob`, `embed.files` and `pattern.match` are tested against one
   table of cases (`tests/std/pattern_cases.lua`) on a fixture tree;
   embed's part runs under `luna run` only (its patterns come from the
   table, and a binary needs literal declarations).
