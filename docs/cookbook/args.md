---
title: Read flags and arguments
order: 20
---

# Read flags and arguments

```lua
-- cli.parse checks the words against the flags and returns the values.
local cli = require("@std.cli")

local result, problem = cli.parse({ "--name", "Ana", "--verbose", "report.txt" }, {
  name = cli.string("--name", "who to greet", { default = "world" }),
  verbose = cli.flag("-v, --verbose", "more output"),
}, "<input>")
if not result then error(problem.message) end

print(result.flags.name, result.flags.verbose, result.args.input)
```

```text
Ana	true	report.txt
```

[`cli.parse`] reads the arguments without printing help or exiting, so the program decides what to do with a wrong argument. Use [`cli.app`] or [`cli.run`] when the program should print help and exit with code `2` on its own.
