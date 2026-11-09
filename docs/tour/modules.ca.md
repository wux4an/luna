---
title: Mòduls i require
order: 60
---

# Mòduls i require

Un mòdul és un fitxer Lua que retorna un valor, normalment una taula de funcions. `require` carrega un mòdul pel seu nom, l'executa una sola vegada i guarda el resultat. Aquest fitxer és un mòdul:

```lua no-run
-- greet.lua
local greet = {}

--- Greets someone by name.
function greet.hello(name)
  return "Hello, " .. name .. "!"
end

return greet
```

Deseu-lo al costat del vostre script. El script el carrega amb `require("greet")`, que vol dir el fitxer `greet.lua`. Un punt al nom és una carpeta: `require("util.text")` carrega `util/text.lua`. Luna busca a la carpeta del script i a la seva carpeta `lib/`.

En un projecte creat amb [`luna init`](../start/project.md), `src/main.lua` carrega `src/greet.lua` de la mateixa manera, perquè tots dos fitxers són a `src/`.

## Carregar només una vegada

El segon `require` d'un nom no torna a executar el fitxer. Retorna la taula que va fer la primera crida:

```lua
local json = require("@std.json")
local again = require("@std.json")
json == again --> true
```

## Mòduls estàndard

Els mòduls que vénen amb luna es diuen `@std.<name>`. El nom `std.<name>` és un àlies del mateix mòdul, així que les dues formes retornen una sola taula:

```lua
local json = require("@std.json")
local alias = require("std.json")
alias == json --> true
type(json.encode) --> "function"
```

Aquestes pàgines escriuen els mòduls estàndard com a [`@std.json`] o [`@std.fs`]. Cada mòdul té la seva pròpia pàgina a la [biblioteca estàndard](../std/index.md).

Següent: [Metataules i objectes](objects.md).
