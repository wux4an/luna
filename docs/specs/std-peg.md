# Spec: `@std.peg`

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-peg`, decision 1).

## Objective

Parsing expression grammars for real parsers (configuration languages,
DSLs, log formats, the AST of `luna lint`/`fmt`), with LPeg — the
standard parser of the Lua world — and its `re` syntax.

## API

`@std.peg` is LPeg 1.1's API, unchanged, plus `peg.re` (LPeg's `re`
module):

```lua
local peg = require("@std.peg")
local P, R, S, C, Ct = peg.P, peg.R, peg.S, peg.C, peg.Ct

local number = C(R("09") ^ 1) / tonumber
local list = Ct(number * ("," * number) ^ 0)
print(list:match("1,2,3")[3])            --> 3

local re = peg.re
print(re.match("hello world", "{%a+} ' ' {%a+}"))   --> hello world
local date = re.compile("{:y: %d^4 :} '-' {:m: %d^2 :}", nil)
```

## Behavior

- Everything LPeg's manual documents (patterns, captures, grammars,
  `peg.version`, `peg.setmaxstack`), and `re.compile`, `re.match`,
  `re.find`, `re.gsub`, `re.updatelocale`.
- `require("lpeg")` is not provided: code written for LPeg uses
  `require("@std.peg")` (one line to change).

## Technical design

Mixed module over **LPeg 1.1.0** (MIT), fetched through
`scripts/deps.lock` (its C sources compile with Lua 5.1). The core is
LPeg's own `luaopen_lpeg` behind `luaopen_std_peg_native`; `re.lua`
(LPeg's, unchanged) is fetched too and embedded in the core, loaded with
an environment whose `require("lpeg")` returns the core.

## Testing strategy

`tests/std/peg_test.lua`: LPeg's own `test.lua` and `re`'s tests (from
the release, run with that same environment), plus examples of grammars
(arithmetic, CSV, JSON) and captures. Runs as a binary on the three
targets.

## Success criteria

1. LPeg's own test suite passes in `luna run` and in binaries.

## Decisions

1. LPeg's API is kept exactly: its documentation and existing code apply.
