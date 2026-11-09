---
title: Errors
order: 50
---

# Errors

`error` atura el programa amb un valor. Sovint el valor és un missatge. `pcall` executa una funció i captura un error, de manera que el programa continua:

```lua
local ok, err = pcall(error, "disk full", 0)
ok --> false
err --> "disk full"
```

El segon argument de `error` indica on apunta el missatge. `0` no afegeix cap posició, com més amunt. `1`, el valor per defecte, afegeix el fitxer i la línia on s'ha cridat `error`. `2` indica qui ha fet la crida. El valor pot ser qualsevol valor de Lua, no només una cadena:

```lua
local ok, e = pcall(error, {code = 404})
ok --> false
e.code --> 404
```

`xpcall` pren un gestor en lloc d'això. El gestor s'executa quan es produeix l'error, i el seu resultat passa a ser el valor de l'error. A Lua 5.1, `xpcall` no passa arguments addicionals a la funció, així que envolteu la crida en una funció:

```lua
local ok, msg = xpcall(function() error("boom", 0) end, function(e) return "handled: " .. e end)
ok --> false
msg --> "handled: boom"
```

## Comprovar un valor amb assert

`assert(value, message)` retorna `value` quan és cert. Si no, llança `message`. Useu-lo quan una fallada ha d'aturar el programa:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
```

## Les fallades esperades retornen un codi

Les funcions que poden fallar per un motiu normal no llancen un error. Retornen `nil`, un missatge i un codi estable. luna ho anomena la convenció d'error, i cada mòdul de [`@std`](../std/index.md) la segueix. El codi indica al vostre programa què ha de fer, i el missatge és per a les persones:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Quan no voleu gestionar el cas, `assert` converteix la fallada en un error:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argument incorrecte, com un nombre on hauria d'anar una ruta, és un error al vostre codi. La funció llança un error per això. [La biblioteca estàndard](../concepts/std.md) explica la convenció amb tot detall.

Següent: [Mòduls i require](modules.md).
