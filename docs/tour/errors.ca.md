---
title: Errors
order: 70
---

# Errors

Al final d'aquesta pàgina sabràs llançar i capturar errors, adjuntar-hi dades, i seguir la convenció de luna per als fracassos esperats. Un error és una crida a `error`, i `pcall` fa de `try`.

## Llançar i capturar

`error(value)` desenrotlla la pila. El valor pot ser qualsevol valor de Lua. `pcall(f, ...)` retorna `true` i els resultats de `f`, o `false` i el valor de l'error. Un error que ningú no captura atura l'script: luna en mostra el missatge i un traceback, i surt amb un codi de sortida diferent de zero:

```lua
pcall(error, "disk full", 0) --> false, "disk full"
pcall(function(a, b) return a + b end, 1, 2) --> true, 3
pcall(error, {code = 404}) --> false, {code = 404}
```

## On apunta el missatge

Per a una cadena, `error` afegeix la posició d'un lloc de la pila de crides, triat pel segon argument. El nivell `1` (per defecte) és la línia que ha cridat `error`. El nivell `2` és la línia que ha cridat la teva funció, cosa que és correcta per a les comprovacions d'arguments. El nivell `0` no n'afegeix cap:

```lua
local function check_port(port)
  if type(port) ~= "number" then error("port must be a number", 2) end
end

local ok, err = pcall(function() check_port("80") end)
err:match(":%d+: (.*)$") --> "port must be a number"
```

## Assert

`assert(value, message)` retorna tots els seus arguments quan `value` és cert. Si no, llança `message`, o `"assertion failed!"`:

```lua
assert(tonumber("42")) --> 42
assert(tonumber("x"), "not a number") --> error: not a number
assert(false) --> error: assertion failed!
```

## Gestors i tornar a llançar

`xpcall(f, handler)` crida `handler` al lloc de l'error, abans que la pila es desenrotlli. Passa `debug.traceback` per obtenir la pila. A Lua 5.1, `xpcall` no passa arguments a `f`, així que envolta la crida. Per gestionar un error només en alguns casos, captura'l i torna'l a llançar amb nivell `0`:

```lua
local ok, trace = xpcall(function() error("config.toml is missing", 0) end, debug.traceback)
trace:find("stack traceback:", 1, true) ~= nil --> true

local function parse(text)
  local ok, err = pcall(function()
    if text == "" then error("empty input", 0) end
    return text
  end)
  if not ok then error("parse failed: " .. err, 0) end
  return err
end
parse("") --> error: parse failed: empty input
```

## Els fracassos esperats retornen un codi

Una funció que falla per un motiu normal, com un fitxer que no existeix, no llança un error. Retorna `nil`, un missatge i un codi estable. luna ho anomena la convenció d'errors, i cada mòdul de [`@std`](../std/index.md) la segueix. El codi és per al teu programa, i el missatge és per a les persones:

```lua
local fs = require("@std.fs")

local text, err, code = fs.read("does-not-exist.txt")
text --> nil
code --> "not_found"
err:match("^[^:]+") --> "fs.read"
```

Per aturar-te davant d'un fracàs, envolta la crida amb `assert`; aquesta rep el missatge com a segon argument:

```lua
local fs = require("@std.fs")
assert(fs.read("does-not-exist.txt")) --> error: fs.read: does-not-exist.txt
```

Un argument incorrecte, com un nombre on hi havia d'anar un camí, és un error al teu codi, així que la funció llança un error. [La biblioteca estàndard](../concepts/std.md) explica la convenció amb detall.

Següent: [Mòduls i require](modules.md).
