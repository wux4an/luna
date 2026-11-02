# Spec: `@std.utf8`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-1-data.md`](../../tasks/archive/std-maps/std-1-data.md)
(id `std-utf8`).

## Objective

Text as characters, not bytes: Lua 5.3's `utf8` library in Lua 5.1, plus
what real programs need — validation, character-wise slicing, display
width for terminals, case mapping and folding, and Unicode normalization.

## API

```lua
local utf8 = require("@std.utf8")

utf8.len("año")                    --> 3
utf8.sub("añoñ", 2, 3)             --> "ño"
utf8.width("日本")                  --> 4 (terminal columns)
utf8.upper("straße")               --> "STRASSE"
utf8.nfc("e\204\129") == "\195\169"  --> true: e + U+0301 composes to é
utf8.fold("Straße") == utf8.fold("STRASSE")  --> true
```

### Lua 5.3's `utf8` (same behavior)

`utf8.char(...)`, `utf8.charpattern`, `utf8.codes(s)`,
`utf8.codepoint(s, i?, j?)`, `utf8.len(s, i?, j?)` (returns
`nil, position` of the first invalid byte, as in 5.3), `utf8.offset(s, n, i?)`.

### Additions

| Function | Result |
|---|---|
| `utf8.valid(s)` | `true`, or `false, position` of the first invalid sequence |
| `utf8.sub(s, i, j?)` | Like `string.sub` by characters (negative indexes from the end) |
| `utf8.reverse(s)` | Characters reversed |
| `utf8.width(s)` | Terminal columns: East Asian Wide/Fullwidth = 2, combining marks and zero-width = 0, others 1 |
| `utf8.truncate(s, columns, tail?)` | At most `columns` wide, never cutting a character, `tail` (e.g. `"…"`) included in the width |
| `utf8.upper(s)`, `utf8.lower(s)` | Full Unicode case mapping (`ß` → `SS`) |
| `utf8.fold(s)` | Full case folding, for caseless comparison |
| `utf8.nfc(s)`, `utf8.nfd(s)` | Canonical composition / decomposition |
| `utf8.sanitize(s, replacement?)` | Invalid sequences replaced (default U+FFFD) |

Functions that take text raise on a non-string; functions that need valid
UTF-8 (`sub`, `width`, case, normalization) return
`nil, message, "invalid"` naming the byte position of the first invalid
sequence.

## Technical design

- Mixed module: `utf8.lua` for the API, `native.c` for decoding, the
  table lookups, case mapping and the normalization algorithms.
- The Unicode tables come from the **Unicode Character Database**
  (UnicodeData.txt, CaseFolding.txt, SpecialCasing.txt,
  DerivedNormalizationProps.txt, EastAsianWidth.txt) of a pinned Unicode
  version, fetched through `scripts/deps.lock` (UCD.zip) and turned into
  compact C tables (two-level lookup) at build time by a generator script
  (like `build/gen/embedded_lua.c`). Only binaries that use `@std.utf8`
  carry them.

## Testing strategy

`tests/std/utf8_test.lua`: Lua 5.3's `utf8.lua` test cases; Markus Kuhn's
UTF-8 stress test (overlongs, surrogates, out-of-range, truncated);
`width` for ASCII, CJK, combining marks, emoji; case mapping and folding
of special cases (`ß`, `İ`, final sigma is out of scope: no locale);
**NormalizationTest.txt** from the same Unicode version for `nfc`/`nfd`
(every line). Runs as a binary on the three targets.

## Success criteria

1. Lua 5.3's behavior for its functions.
2. Every line of NormalizationTest.txt passes.

## Decisions

1. Normalization and full case folding included (decision form).
2. Locale-independent: no Turkish or Lithuanian casing rules.
3. Strict decoding everywhere (RFC 3629, Unicode table 3-7): surrogates
   are invalid, as in Lua 5.4's default mode; Lua 5.3 accepted them.
   `utf8.char` keeps Lua 5.3's range (0..0x10FFFF) and does not reject
   surrogates.
4. `utf8.charpattern` is `"[%z\1-\127\194-\244][\128-\191]*"`: Lua 5.1
   patterns end at a literal `\0`, so the zero byte is `%z`.
5. `utf8.sanitize` replaces each maximal invalid subpart (the bytes that
   began a valid sequence before it broke, or one byte) with one
   replacement, Unicode's recommended practice (table 3-8).
6. `utf8.reverse` needs valid UTF-8 too and returns `invalid` otherwise.
7. Text arguments must be strings, including in Lua 5.3's functions
   (5.3 converted numbers).
8. Unicode 17.0.0. The UCD files are fetched into `build/unicode/ucd/`
   (not into `src/std/utf8/deps/`, which is copied to `lib/luna/std/` and
   hashed into the cache key of every build of the module); the generator
   (`scripts/xmake/unicode.lua`, run by the `deps` target) writes one
   header, `src/std/utf8/deps/unicode/tables.h`, which both luna and
   `luna build` compile. A stamp with the UCD's and the generator's sha256
   skips it on no-op builds. `utf8.unicode` is the version.
9. Table layout: two two-level lookups with 128-code-point blocks,
   properties (width, combining class, decomposes) and case mappings
   (single code points as deltas, longer ones as sequences), plus sorted
   tables of full canonical decompositions and primary composites (binary
   search); Hangul is algorithmic. About 100 KB: a binary that uses
   `@std.utf8` is ~120 KB larger than hello world.
10. Width: 0 for `Mn`, `Me`, `Cf`, `Cc`, U+200B and the Hangul medial
    vowels and final consonants (a conjoining syllable is as wide as its
    leading consonant); 2 for East Asian Wide and Fullwidth (which covers
    emoji presentation); 1 otherwise, ambiguous characters included. The
    soft hyphen is 1.
11. Composition exclusions come from `Full_Composition_Exclusion`
    (DerivedNormalizationProps.txt), which already includes singletons
    and non-starter decompositions.
12. NormalizationTest.txt is read from `build/unicode/ucd/` by the test,
    which runs from the repository root (`luna test` and `binaries.sh`
    both do); characters not in its part 1 are checked to be invariant in
    chunks separated by NUL, which composes with nothing.
