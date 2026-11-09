---
title: Lee banderas y argumentos
order: 20
---

# Lee banderas y argumentos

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

[`cli.parse`] lee los argumentos sin imprimir la ayuda ni salir, así que el programa decide qué hacer con un argumento incorrecto. Usa [`cli.app`] o [`cli.run`] cuando el programa deba imprimir la ayuda y salir con el código `2` por su cuenta.
