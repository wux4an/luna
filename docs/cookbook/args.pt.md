---
title: Ler opções e argumentos
order: 20
---

# Ler opções e argumentos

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

[`cli.parse`] lê os argumentos sem imprimir a ajuda nem sair do programa, então o programa decide o que fazer com um argumento errado. Use [`cli.app`] ou [`cli.run`] quando o programa deve imprimir a ajuda e sair com o código `2` por conta própria.
