# Spec: `@std.collections`

Status: **implemented**. Map: [`tasks/archive/std-maps/std-3-toolbox.md`](../../tasks/archive/std-maps/std-3-toolbox.md)
(id `std-collections`).

## Objective

The data structures Lua lacks, with predictable complexity: sets,
ordered maps, double-ended queues, priority queues, LRU caches, counters
and tables with defaults.

## API

```lua
local collections = require("@std.collections")

local seen = collections.Set({"a", "b"})
seen:add("c")
print(seen:has("a"), #seen, seen:union(other):to_list())

local queue = collections.Deque()
queue:push_back(1); queue:push_front(0); print(queue:pop_front())

local tasks = collections.Heap(function(a, b) return a.priority < b.priority end)
tasks:push({priority = 2}); print(tasks:pop().priority)

local cache = collections.LRUCache(100)
cache:set("k", v); print(cache:get("k"))

local words = collections.Counter(list); print(words:most_common(3))
```

| Type | Operations (complexity) |
|---|---|
| `Set(items?)` | `add`, `remove`, `has` (O(1)); `union`, `intersection`, `difference`, `symmetric_difference`, `is_subset`, `is_superset`; `values()` in insertion order, `to_list()`, `len()`, `==` |
| `OrderedMap()` | `set` (`nil` deletes), `get(key, default)`, `has`, `delete` (O(1)), `keys`/`pairs` in insertion order, `move_to_end(key, last?)`, `first`, `last`, `len` |
| `Deque(items?)` | `push_back`, `push_front`, `pop_back`, `pop_front`, `peek_*` (O(1)), `values()`, `len`, `clear` |
| `Heap(less?)` | `push`, `pop` (O(log n)), `peek` (O(1)); min-heap by default |
| `LRUCache(capacity, opts?)` | `get`, `set`, `delete`, `has` (O(1)); `opts.on_evict(key, value)` |
| `Counter(items?)` | `add(x, n?)`, `subtract(x, n?)`, `count(x)`, `most_common(n?)` (ties in insertion order), `total`, `pairs`, `+`/`-` (positive counts kept) |
| `DefaultTable(factory)` | A table whose missing keys are created by `factory(key)` |

## Behavior

- Iteration order is always defined (insertion order), so output is
  deterministic.
- `nil` cannot be an element or key (as in Lua tables); NaN raises.
- Sizes come from `:len()` (Lua 5.1 honors `__len` only for userdata).

## Technical design

Pure Lua; each type is a class from `@std.class`. Ordered structures keep
a doubly linked list in tables (no table.remove shifting).

## Testing strategy

`tests/std/collections_test.lua`: each operation and its edge cases
(empty, one element, many); insertion order through removals; heap
property under random pushes and pops against a sorted list; LRU
eviction order and `on_evict`; counter ties. Runs as a binary.

## Success criteria

1. Operations meet their stated complexity (a test times 10^5 operations
   against 10^4 and checks linear growth).

## Decisions

1. Insertion order everywhere (determinism), as Python's dict and Set.
2. `#` on these tables cannot be overloaded in Lua 5.1 (only userdata
   honor `__len`): every type has `:len()`.
3. Every type is an `@std.class` class (`class.is_instance` works on
   them). Ordered keys are a doubly linked list in three tables (next,
   prev, presence): O(1) removal; the deque keeps head and tail indexes.
4. `Heap:pop` moves the last item to the root with two assignments: a
   multiple assignment to the same slot (when one item is left) has an
   undefined order in Lua, which looped forever in a first version.
5. `LRUCache:peek` reads without making the entry recent; `clear` does
   not call `on_evict`.
