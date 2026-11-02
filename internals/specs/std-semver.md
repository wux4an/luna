# Spec: `@std.semver`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-2-text.md`](../../tasks/archive/std-maps/std-2-text.md)
(id `std-semver`).

## Objective

Semantic Versioning 2.0.0: parse, compare and match versions against
ranges, with the range language people already know from npm. It is the
base of `luna add` and `Luna.lock` (dependency resolution).

## API

```lua
local semver = require("@std.semver")

local v = assert(semver.parse("1.4.0-beta.2+build.7"))
print(v.major, v.minor, v.patch, v.prerelease[1], v.build[1])  --> 1 4 0 beta build
semver.compare("1.0.0-alpha", "1.0.0")              --> -1
semver.satisfies("1.4.2", "^1.2.0")                 --> true
semver.max_satisfying({"1.2.0", "1.9.3", "2.0.0"}, "~1.2 || ^1.9")  --> "1.9.3"
semver.increment("1.4.2", "minor")                  --> "1.5.0"
```

| Function | Result |
|---|---|
| `semver.parse(s, opts?)` | A version: `{major, minor, patch, prerelease, build}` with `tostring`, `==`, `<`, `<=`; `opts.loose` accepts a leading `v`/`=` and spaces; `nil, message, "invalid"` otherwise |
| `semver.valid(s)` | Boolean (strict) |
| `semver.compare(a, b)` | -1, 0, 1 by SemVer precedence (build metadata ignored) |
| `semver.range(s)` | A parsed range with `:test(v)`; `nil, message, "invalid"` |
| `semver.satisfies(v, range)` | Boolean |
| `semver.max_satisfying(list, range)`, `semver.min_satisfying` | The highest/lowest matching version string, or `nil` |
| `semver.sort(list, opts?)` | Sorted copy (ascending; `opts.descending`) |
| `semver.increment(v, part, preid?)` | `"major"`, `"minor"`, `"patch"`, `"premajor"`, `"preminor"`, `"prepatch"`, `"prerelease"`, `"release"` (drops the prerelease) |

Versions may be given as strings or parsed versions everywhere.

### Ranges (node-semver's grammar)

- Comparators: `=1.2.3`, `>1.2.3`, `>=`, `<`, `<=`, separated by spaces
  (all must match); sets joined with `||` (any must match).
- `x`, `X`, `*` and missing parts: `1.2.x`, `1.x`, `*`, `1.2` (= `1.2.x`).
- `~1.2.3` (patch updates), `^1.2.3` (compatible: left-most non-zero part
  fixed: `^0.2.3` is `>=0.2.3 <0.3.0`), hyphen ranges `1.2 - 2.3.4`.
- Prereleases only match a range when a comparator of the same
  `major.minor.patch` has a prerelease (`>=1.2.3-beta` matches
  `1.2.3-rc.1`, not `1.2.4-beta`), as in npm, unless
  `opts.include_prerelease`.

## Behavior

- Precedence follows SemVer 2.0.0 §11 (numeric identifiers compare
  numerically and below alphanumeric ones; a version with a prerelease is
  lower than without).
- Numbers above 2^53 are invalid (no exact Lua number).
- Malformed versions and ranges are `invalid` data errors; non-string
  arguments raise.

## Technical design

Lua module. Ranges compile to a list of comparator sets, as node-semver
does, so `satisfies` and `max_satisfying` are simple loops.

## Testing strategy

`tests/std/semver_test.lua`: the SemVer 2.0.0 examples (precedence chain
`1.0.0-alpha < 1.0.0-alpha.1 < … < 1.0.0`), valid/invalid strings from
the specification's regular expression; node-semver's range fixtures
(`range-include`/`range-exclude` cases, adapted into the test), increments,
loose parsing. Runs as a binary on the three targets.

## Success criteria

1. Every SemVer 2.0.0 example and the adapted node-semver fixtures pass.

## Decisions

1. node-semver's range grammar and prerelease rule: the most widely
   documented; Cargo's `^`/`~` mean the same.
2. Strict versions have no `v` prefix (SemVer's grammar); `opts.loose`
   accepts spaces and leading `v`/`=`. Comparators inside ranges accept a
   `v` prefix, as in node-semver. node-semver's own loose mode (e.g.
   `1.2.3pre` without a hyphen) is not offered.
3. `satisfies` and `Range:test` give `false` for a malformed version (as
   node-semver); a malformed range is `nil, message, "invalid"`.
4. Increments follow node-semver, including `release` and identifiers
   with dots (`3.0.0-alpha.beta.5.4` + `prerelease`, `"alpha.beta"` →
   `3.0.0-alpha.beta.5.5`): the bumped number is kept when the prerelease
   starts with the identifier's parts followed by a number.
5. The fixtures (`tests/std/semver_cases.lua`) are node-semver's
   `range-include`, `range-exclude`, `comparisons` and `increments` cases
   without the loose-mode ones, with its ISC notice: 120, 91, 19 and 89
   cases.
