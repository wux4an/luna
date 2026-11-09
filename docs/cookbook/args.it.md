---
title: Leggi flag e argomenti
order: 20
---

# Leggi flag e argomenti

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

[`cli.parse`] legge gli argomenti senza stampare l'aiuto né uscire, quindi il programma decide che cosa fare con un argomento sbagliato. Usa [`cli.app`] o [`cli.run`] quando il programma deve stampare l'aiuto e uscire da solo con il codice `2`.
