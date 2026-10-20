-- E08xx: `luna test`.
return {
    {
        code = "E0801", name = "test-failed",
        summary = "a test's assertion failed or the test raised",
        explain = [===[
A test (`test("name", fn)`) failed: an assertion (`test.eq`, `test.ok`…)
did not hold, or the function raised. The summary names the file and the
test; the message says what was expected and what came.

```lua
test("adds", function() test.eq(add(1, 2), 4) end)
```

Fix the code or the expectation:

```lua
test("adds", function() test.eq(add(1, 2), 3) end)
```
]===],
    },
    {
        code = "E0802", name = "test-file-crashed",
        summary = "a test file's process ended with an error or a signal",
        explain = [===[
Each test file runs in a process of its own; this one ended with an exit
code other than 0 or was killed by a signal (an `os.exit(1)` in the
code under test, a crash of a native module), after reporting.

```lua
test("exits", function() os.exit(3) end)
```

Do not exit from code under test; return an error instead:

```lua
test("fails cleanly", function() test.eq(run(), nil) end)
```
]===],
    },
    {
        code = "E0803", name = "test-timed-out",
        summary = "a test file ran past its time limit",
        explain = [===[
A file is killed after `--timeout` seconds (`[test] timeout`, 60 by
default): a loop that never ends, a wait nothing wakes, a network call
that hangs.

```lua
test("waits", function() while true do end end)
```

Bound the waits, or give slow files more time:

```lua
-- luna test --timeout 300
```
]===],
    },
    {
        code = "E0804", name = "test-no-report",
        summary = "a test file's process ended before reporting its results",
        explain = [===[
The file's process ended before `luna test` got its counts: a syntax
error, an error outside any test, `os.exit` at the top level, a crash.
Its output, printed above, says why.

```lua
local x = require("missing_module")
test("never runs", function() end)
```

Fix what the output shows, then run the file alone:

```lua
-- luna test tests/that_test.lua
```
]===],
    },
}
