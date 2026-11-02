# Spec: `@std.tablex`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-tablex`).

## Objective

The table helpers every Lua program rewrites: keys and values, functional
operations over lists and maps, deep copy and comparison, merging,
slicing, grouping and a stable sort — tested once, deterministic, and
annotated for LuaLS.

## API

```lua
local tablex = require("@std.tablex")

tablex.keys({b = 1, a = 2})                    --> {"a", "b"}   (sorted)
tablex.map({1, 2, 3}, function(x) return x * 2 end)   --> {2, 4, 6}
tablex.filter(users, function(u) return u.active end)
tablex.reduce({1, 2, 3}, function(acc, x) return acc + x end, 0)   --> 6
local copy = tablex.copy(config, {deep = true})
tablex.equal({a = {1}}, {a = {1}})             --> true
tablex.deep_merge(defaults, overrides)
tablex.slice({1, 2, 3, 4}, 2, -2)              --> {2, 3}
tablex.group_by(people, "city")                --> {Lima = {...}, Quito = {...}}
tablex.sort_by(people, "age")                  -- stable, a new list
```

| Function | Result |
|---|---|
| `keys(t)`, `values(t)`, `items(t)` | Keys (sorted: numbers, then strings, then others), the values in that key order, `{key, value}` pairs |
| `size(t)`, `is_empty(t)`, `is_list(t)` | Number of keys; no keys; keys exactly 1..n |
| `map(t, fn)`, `filter(t, fn)`, `reduce(t, fn, init)` | Lists give lists, maps give maps (`fn(value, key)`) |
| `find(t, fn)`, `any(t, fn)`, `all(t, fn)`, `count(t, fn)` | First value and key that match; predicates |
| `copy(t, opts?)` | Shallow, or `deep = true` (cycles and shared tables kept as in the original; `metatables = true` copies them too) |
| `equal(a, b)` | Deep equality (cycles handled, metatables ignored, NaN equal to NaN) |
| `merge(a, b, ...)`, `deep_merge(a, b, ...)` | A new table, later tables win; `deep_merge` merges nested maps (lists are replaced) |
| `slice(list, i, j?)`, `reverse(list)`, `flatten(list, depth?)` | Negative indices count from the end |
| `unique(list, key?)`, `zip(a, b, ...)`, `chunk(list, n)`, `partition(list, fn)` | Order kept |
| `group_by(list, key)`, `index_by(list, key)`, `count_by(list, key)` | `key` is a field name or a function |
| `sort_by(list, key, opts?)` | A new list sorted by the key, **stable**; `opts.reverse`; `key` is a field name or a function |
| `invert(t)`, `pick(t, keys)`, `omit(t, keys)`, `get(t, path)`, `set(t, path, v)` | `path` is `"a.b.c"` or a list of keys |

## Behavior

- Functions never change their arguments; they return new tables
  (except `set`, which is meant to).
- A "list" is a table with keys exactly 1..n; other tables are maps.
- Errors in arguments raise (they are programming errors).

## Technical design

Pure Lua. `sort_by` is a merge sort (stable, O(n log n)) that precomputes
each key once. `keys` uses the key order of `fmt.inspect` (numbers, then
strings, then others by type and `tostring`).

## Testing strategy

`tests/std/tablex_test.lua`: every function on lists, maps, empty
tables and edge indices; deep copy and equality with cycles and shared
subtables; merge precedence; stability of `sort_by` over many equal
keys; arguments left unchanged. Runs as a binary on the three targets.

## Success criteria

1. `sort_by` is stable and `keys` deterministic across runs and targets.

## Decisions

1. `keys` is sorted (map review: determinism over speed); `pairs` is
   there for unordered iteration.
2. `deep_merge` is its own function instead of a `{deep = true}` last
   argument: a trailing table would be ambiguous (it may be data).
3. Merged tables never share nested tables with the arguments (they are
   copied), so changing the result never changes a default.
4. `reduce` without an initial value starts with the first value (in
   key order) and raises on an empty table; `find`/`reduce` visit maps
   in `keys` order, so their results are deterministic.
5. `unique` treats NaN as one value; `get`/`set` paths turn numeric
   parts into indexes (`"list.1.x"`).
