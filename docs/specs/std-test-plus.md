# Spec: `@std.test` additions (round 3)

Status: **draft**. Map: [`tasks/std-3-toolbox.md`](../../tasks/std-3-toolbox.md)
(id `std-test-plus`). Extends [`luna-test.md`](luna-test.md).

## Objective

What larger test suites need: skipping and focusing, setup and teardown,
snapshots of complex values, spies and temporary replacements, and fake
time for code that sleeps or reads the clock.

## API

```lua
local test = require("@std.test")

test.describe("store", function()
    local db
    test.before_each(function() db = open_temp() end)
    test.after_each(function() db:close() end)

    test("saves", function() … end)
    test.skip("slow migration", function() … end)
    test.only("this one while debugging", function() … end)
    test.todo("handles conflicts")

    test("report", function()
        test.snapshot(render_report(db))           -- compared with the stored one
    end)

    test("retries", function()
        local send = test.spy(function() return nil, "down" end)
        test.mock(net, "send", send)               -- restored after the test
        client:post("x")
        test.eq(send.calls, 3)
    end)

    test("expires", function()
        local clock = test.fake_time()             -- @std.time now/monotonic/sleep
        cache:set("k", 1, {ttl = 60})
        clock:advance(61)
        test.eq(cache:get("k"), nil)
    end)
end)
```

| Addition | Behavior |
|---|---|
| `test.skip(name, fn)`, `test.todo(name)` | Reported as skipped/todo, never run; they do not fail the file |
| `test.only(name, fn)` | When a file has any `only`, only those run (the file's summary says so) |
| `before_all`, `after_all`, `before_each`, `after_each` | Per `describe` (and the file); `after_*` run even when the test fails |
| `test.snapshot(value, name?)` | Compares `serialize.dump(value, {pretty = true})` with the stored snapshot in `__snapshots__/<file>.snap` next to the test; a missing one is written; `luna test --update-snapshots` rewrites them |
| `test.spy(fn?)` | A callable that records `calls` and `args` (and calls `fn`) |
| `test.mock(table, key, value)` | Replaces `table[key]` until the test ends |
| `test.fake_time(start?)` | Replaces `@std.time`'s `now`, `monotonic` and `sleep` until the test ends: `sleep` advances the fake clock instantly; `:advance(seconds)`, `:set(t)` |

## Behavior

- Hooks, mocks and fake time are undone in reverse order, whatever the
  test's outcome.
- Snapshot files are deterministic (sorted keys) and readable; a
  mismatch shows a line diff (`text.diff`).
- `luna test`'s summary counts skipped and todo tests separately.

## Technical design

Lua, in `src/std/test/test.lua`; snapshots use `@std.serialize`; fake
time swaps the functions of the loaded `@std.time` table (code that
copied `time.now` into a local before the test keeps the real one: the
documentation says so). `luna test` gains `--update-snapshots` (passed to
the children).

## Testing strategy

`tests/test/` fixtures run with `luna test` and their output checked:
skip/todo/only, hook order with failures, snapshot creation, match,
mismatch diff and update, spies and mocks restored after failures, fake
time with code that sleeps. The existing `@std.test` tests stay
unchanged.

## Success criteria

1. Every existing test file keeps its exact output.

## Decisions

1. Snapshots are Lua (`serialize`), not JSON: they keep integer keys,
   int64 and every byte.
