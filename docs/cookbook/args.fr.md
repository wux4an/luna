---
title: Lire les options et les arguments
order: 20
---

# Lire les options et les arguments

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

[`cli.parse`] lit les arguments sans afficher l'aide ni quitter, donc le programme décide quoi faire d'un mauvais argument. Utilisez [`cli.app`] ou [`cli.run`] quand le programme doit afficher l'aide et quitter seul avec le code `2`.
