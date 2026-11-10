---
title: Executa altres programes
order: 190
---

# Executa altres programes

[`@std.process`] executa altres programes i llegeix el que imprimeixen, o els inicia i es comunica amb ells mentre s'executen. Dona el programa i els seus arguments com a llista. Els exemples de sota executen `luna` mateix, que sempre hi és, així que poden executar-se a les proves. Els altres programes segueixen el mateix patró.

## Executa un programa i llegeix la seva sortida

[`process.run`] executa un programa fins al final i retorna el resultat. El resultat té l'estat de sortida a `code`, la sortida a `stdout` i `stderr`, i el senyal `ok`, que és `true` per a l'estat `0`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "version" }))
result.ok --> true
result.stdout:match("^luna ") --> "luna "
```

Un programa que acaba amb un altre estat no és un error per a [`process.run`]. Comprova `ok` o `code`:

```lua
local process = require("@std.process")
local env = require("@std.env")

local result = assert(process.run({ env.executable(), "no-such-command" }))
result.ok --> false
result.code --> 2
```

[`process.output`] és la forma curta per a un programa que ha de tenir èxit. Retorna la sortida, o `nil` amb un missatge i un codi quan el programa falla.

## Defineix el directori i un límit de temps

Passa `cwd` per executar el programa en un altre directori. Passa `timeout` en segons, i el programa s'atura quan s'acaba el temps. El resultat té aleshores `timed_out` activat:

```lua no-run
local process = require("@std.process")

local result = assert(process.run({ "make", "-j4" }, { cwd = "build", timeout = 600 }))
if result.timed_out then
  print("the build took longer than 10 minutes")
end
```

## Parla amb un programa en execució

[`process.spawn`] inicia el programa i retorna a l'instant. Amb `stdin = "pipe"` i `stdout = "pipe"`, l'entrada i la sortida del programa són canonades que el programa pot llegir i escriure mentre s'executa. Espera el programa amb `child:wait`:

```lua no-run
local process = require("@std.process")

local child = assert(process.spawn({ "sort" }, { stdin = "pipe", stdout = "pipe" }))
child:write("pear\napple\n")
child:close_stdin()
for line in child:lines() do print(line) end
child:wait()
```

## Què pot sortir malament

- `not_found`: el programa no és a `PATH`. Dona-li el camí complet, o comprova l'ortografia.
- `permission`: el fitxer no és executable. Comprova'n el mode amb [`fs.stat`].
- Un programa que espera entrada no acaba. Dona-li un valor a `stdin`, o tanca'l, o dona-li un `timeout`.

```lua
local process = require("@std.process")

local result, message, code = process.run({ "no-such-program-xyz" })
result --> nil
code --> "not_found"
```

## Vegeu també

- [Executa coses al mateix temps](tasks.md): esperar diversos programes alhora.
- [Llegeix, escriu i vigila fitxers](files.md): els fitxers que llegeix i escriu un programa.
