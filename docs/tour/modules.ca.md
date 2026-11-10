---
title: Mòduls i require
order: 80
---

# Mòduls i require

Al final d'aquesta pàgina sabràs dividir un programa en fitxers, saber on els busca luna, i executar codi al seu propi entorn.

## Un mòdul és un fitxer que retorna un valor

Un mòdul és un fitxer Lua que retorna un valor, normalment una taula de funcions. Les locals són privades; només la taula retornada és pública. No creïs globals en un mòdul.

```lua no-run
-- greet.lua
local greet = {}

function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Desa'l al costat del teu script i carrega'l amb `require("greet")`. Un punt al nom és un directori: `require("util.text")` carrega `util/text.lua`.

## On busca luna

A `luna run`, luna busca al directori de l'script i al seu directori `lib/`, i a cap altre lloc del disc. La cerca comença des de l'script, no des del directori de treball. En un projecte creat amb [`luna init`](../start/project.md), `src/main.lua` carrega `src/greet.lua` de la mateixa manera, i `luna test` hi afegeix el mateix directori. [Projectes i arrels](../concepts/roots.md) en té els detalls. Un mòdul que falta llança un error que enumera els llocs on ha buscat:

```lua
require("not_a_module") --> error: module 'not_a_module' not found
```

## Carregar només una vegada

El primer `require` executa el fitxer i guarda el seu resultat a `package.loaded`. Les crides posteriors retornen el valor guardat. `package.preload` conté funcions carregadores que s'executen abans de cap cerca de fitxers. Un mòdul que no retorna res es guarda com a `true`:

```lua
local loads = 0
package.preload["settings"] = function()
  loads = loads + 1
  return {port = 8080}
end

require("settings") == require("settings") --> true
loads --> 1
```

Dos mòduls que es requereixen en bucle reben una taula sense acabar: mou el codi compartit a un tercer mòdul.

## Mòduls estàndard

Els mòduls que venen amb luna són `@std.<name>`, i `std.<name>` és un àlies del mateix mòdul. En un binari fet amb `luna build`, són dins del binari. Cada mòdul té una pàgina a la [biblioteca estàndard](../std/index.md):

```lua
local json = require("@std.json")
require("std.json") == json --> true
```

## Codi des de cadenes i entorns

`loadstring(text, name)` compila un text i retorna una funció, o `nil` i un missatge. `loadfile` fa el mateix amb un fitxer, i `dofile` a més l'executa. A Lua 5.1 cada funció té un entorn, la taula on viuen els seus noms globals (per defecte `_G`). `setfenv(f, env)` el canvia i `getfenv(f)` el llegeix, i així és com s'executa codi en un sandbox:

```lua
local chunk = assert(loadstring("answer = 42; return answer"))
local env = {}
setfenv(chunk, env)
chunk() --> 42
env.answer --> 42
answer --> nil
```

Un entorn buit amaga totes les funcions, fins i tot `print`: hi has de copiar els noms que permetis. La funció de Lua 5.1 `module(name, ...)` crea globals, i les versions posteriors l'han eliminada. Retorna una taula.

Següent: [Metataules i objectes](objects.md).
