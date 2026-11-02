# Spec: `@std.iter`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-iter`).

## Objective

Lazy iterators that chain: process large or infinite sequences without
building intermediate tables, and use them directly in a `for` loop.

## API

```lua
local iter = require("@std.iter")

for i, x in iter.range(1, math.huge):map(function(x) return x * x end)
        :filter(function(x) return x % 3 == 0 end):take(5):enumerate() do
    print(i, x)
end
local words = iter.values(lines):flat_map(text.split):collect()
local total = iter.range(1, 100):reduce(function(a, b) return a + b end)
```

| Function | Result |
|---|---|
| `iter.range(a, b?, step?)` | Numbers (inclusive), `b` defaults to infinity |
| `iter.values(list)`, `iter.pairs(t)`, `iter.ipairs(list)`, `iter.chars(s)`, `iter.bytes(s)`, `iter.split(s, sep)` | Sources |
| `iter.from(fn, state, init)` | Wraps any Lua iterator (`iter.from(io.lines("f"))`, `iter.from(pairs(t))`) |
| `iter.rep(value, n?)`, `iter.cycle(list)`, `iter.chain(a, b, ...)`, `iter.zip(a, b, ...)` | Combinators |
| `:map(fn)`, `:filter(fn)`, `:flat_map(fn)`, `:take(n)`, `:skip(n)`, `:take_while(fn)`, `:skip_while(fn)`, `:enumerate()`, `:chunks(n)`, `:windows(n)`, `:unique()`, `:tap(fn)` | Lazy steps |
| `:collect()`, `:to_map()`, `:reduce(fn, init?)`, `:sum()`, `:count()`, `:first()`, `:last()`, `:nth(n)`, `:min(key?)`, `:max(key?)`, `:any(fn)`, `:all(fn)`, `:each(fn)`, `:join(sep)` | Consumers |

## Behavior

- An iterator is callable, so `for … in it do` works; it yields one or
  more values per step (`iter.pairs` yields key and value; `map` receives
  them all and may return several).
- Lazy: nothing runs until a consumer or a `for` loop pulls values;
  `take` stops pulling from its source.
- An iterator is single-use (as Lua's own iterators).

## Technical design

Pure Lua. Each step is a closure over its source; no coroutines (they
cost more and cannot cross C calls in Lua 5.1).

## Testing strategy

`tests/std/iter_test.lua`: every source, step and consumer; laziness
(a source that counts pulls); infinite sources with `take`;
multi-value steps; single use. Runs as a binary on the three targets.

## Success criteria

1. `take(n)` on an infinite source finishes and pulls exactly `n` values.

## Decisions

1. Closures, not coroutines.
2. A step whose first value is `nil` ends the iterator (as in a `for`
   loop); `map` returning `nil` first therefore ends it too.
3. Steps that build collections (`collect`, `chunks`, `windows`,
   `unique`, `sum`, `min`, `max`, `join`) use each step's first value;
   `to_map` uses the first two; `map`, `filter`, `tap`, `each`, `any`
   and `all` receive all of them.
4. `iter.pairs` follows `next` (unordered); `tablex.items` gives a sorted
   list when order matters. `iter.chars` splits UTF-8 (an invalid byte is
   its own item).
