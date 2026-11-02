# Spec: `@std.text`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-text`).

## Objective

The string work every program repeats — splitting, trimming, padding,
wrapping, case styles, slugs, edit distance and line diffs — correct for
UTF-8 text and terminal widths, so nobody writes these helpers again.

## API

```lua
local text = require("@std.text")

text.split("a, b,,c", ",", {trim = true, skip_empty = true})  --> {"a", "b", "c"}
text.pad_left("日本", 6)              --> "  日本" (columns, not bytes)
text.wrap(long, 72)                   --> lines joined with "\n", at word boundaries
text.snake("HTTPServerError")         --> "http_server_error"
text.slug("Ñandú: año 2026!")         --> "nandu-ano-2026"
text.levenshtein("kitten", "sitting") --> 3
print(text.diff(old, new, {from = "a.txt", to = "b.txt"}))  -- unified diff
```

### Splitting and lines

| Function | Result |
|---|---|
| `text.split(s, sep, opts?)` | Plain (no patterns) split; `opts.trim`, `opts.skip_empty`, `opts.max` (at most `max` parts, the last keeps the rest) |
| `text.lines(s)` | Iterator over lines without their terminators (`\n`, `\r\n`, `\r`); a final empty line is not yielded |
| `text.replace(s, old, new, n?)` | Plain replace of the first `n` (default all) occurrences; returns the text and the count |
| `text.escape_pattern(s)` | `s` with Lua pattern magic characters escaped |

### Whitespace, width and layout

| Function | Result |
|---|---|
| `text.trim(s, chars?)`, `text.ltrim`, `text.rtrim` | Unicode whitespace (or the characters of `chars`) removed |
| `text.pad_left(s, width, char?)`, `pad_right`, `pad_center` | Padded to `width` terminal columns (`utf8.width`) with `char` (default space) |
| `text.wrap(s, width, opts?)` | Word-wrapped to `width` columns; `opts.indent` (first line), `opts.hanging` (other lines), `opts.break_words` (cut words longer than the width; default true) |
| `text.dedent(s)` | The common leading whitespace removed from every non-blank line |
| `text.indent(s, prefix)` | `prefix` added to every non-blank line |

### Case and identifiers

| Function | Result |
|---|---|
| `text.snake(s)`, `text.kebab(s)`, `text.camel(s)`, `text.pascal(s)`, `text.constant(s)`, `text.title(s)` | Case styles; words are split at spaces, `_`, `-`, and lower→upper and acronym→word boundaries (`HTTPServer` → `http`, `server`) |
| `text.slug(s, opts?)` | Lowercase ASCII letters and digits joined by `opts.separator` (`-`): accents removed through NFD, other characters dropped |

### Comparison

| Function | Result |
|---|---|
| `text.levenshtein(a, b)` | Edit distance in characters |
| `text.similarity(a, b)` | `1 - distance / max(length)` in [0, 1] |
| `text.diff(a, b, opts?)` | Unified diff of the lines of `a` and `b` (Myers); `opts.context` (3), `opts.from`, `opts.to` (header names); `""` when equal |

## Behavior

- Functions that measure or change characters (`pad_*`, `wrap`,
  `levenshtein`, case styles, `slug`, `trim` with Unicode whitespace)
  need valid UTF-8 and return `nil, message, "invalid"` otherwise;
  byte-level ones (`split`, `replace`, `lines`, `escape_pattern`) accept
  any bytes.
- Case styles and `slug` use `@std.utf8`'s full case mapping and NFD, so
  they work beyond ASCII (`text.snake("ÉtéÀParis")` → `"été_à_paris"`).
- Non-string arguments raise.

## Technical design

Lua module over `@std.utf8` (width, case mapping, NFD). Diff: Myers' O(ND)
algorithm on lines, hunks with context like GNU diff's unified format.

## Testing strategy

`tests/std/text_test.lua`: every function with ASCII, CJK, combining
marks and emoji; case-style boundaries (acronyms, digits); slugs of
accented text; Levenshtein reference pairs; diffs compared with GNU
`diff -u` output for fixed inputs (expected text in the test); invalid
UTF-8. Runs as a binary on the three targets.

## Success criteria

1. Width-aware functions never misalign CJK or emoji text.
2. `text.diff` output applies with `patch` (checked once, recorded).

## Decisions

1. Width and truncation are `@std.utf8`'s (`utf8.width`,
   `utf8.truncate`): `text` does not repeat them.
2. Plain splitting only: patterns stay in `string`, regular expressions
   in round 3's `regex`.
3. Words for case styles split at separators (whitespace, ASCII
   punctuation), at lower→upper and before the last capital of an
   acronym (`HTTPServer` → `HTTP`, `Server`); never between letters and
   digits (`utf8`, `html5`, `user_id2fa` stay whole). Upper and lower are
   `utf8.upper`/`utf8.lower` changing the character.
4. `split(s, "")` splits into characters; `replace` with an empty search
   string raises.
5. `slug` keeps ASCII letters and digits only: characters without an
   ASCII base (CJK, emoji) are dropped, so `text.slug("日本")` is `""`.
6. The diff is Myers' (a minimal diff); hunks merge when fewer than
   2 × context unchanged lines separate them, and the last line without a
   line break is marked `\ No newline at end of file`, as GNU diff does.
   300 random pairs of texts were checked once: GNU `patch` applies every
   diff and gives the second text.
