---
title: Llegeix les opcions i els arguments
order: 20
---

# Llegeix les opcions i els arguments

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

[`cli.parse`] llegeix els arguments sense imprimir l'ajuda ni sortir, de manera que el programa decideix què fer amb un argument incorrecte. Usa [`cli.app`] o [`cli.run`] quan el programa hagi d'imprimir l'ajuda i sortir amb el codi `2` per si mateix.
