---
title: Citește steaguri și argumente
order: 20
---

# Citește steaguri și argumente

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

[`cli.parse`] citește argumentele fără să afișeze ajutorul și fără să iasă, deci programul decide ce să facă cu un argument greșit. Folosește [`cli.app`] sau [`cli.run`] când programul trebuie să afișeze singur ajutorul și să iasă cu codul `2`.
