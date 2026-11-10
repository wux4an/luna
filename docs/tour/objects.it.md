---
title: Metatabelle e oggetti
order: 90
---

# Metatabelle e oggetti

Alla fine di questa pagina sai cambiare il comportamento delle tabelle con le metatabelle, e scrivere classi con l'ereditarietà. Lua non ha classi: una tabella con una metatabella basta per costruire oggetti.

## Metatabelle

Una metatabella è una tabella i cui campi, i metametodi, Lua legge quando un'operazione ne ha bisogno. `setmetatable(t, mt)` la imposta e restituisce `t`. `getmetatable(t)` la legge. Molte tabelle possono condividere la stessa metatabella.

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index e newindex

Quando leggi una chiave che la tabella non ha, Lua usa il `__index` della sua metatabella: una tabella da cui leggere, oppure una funzione chiamata con la tabella e la chiave. `__newindex` viene eseguito quando assegni a una chiave che la tabella non ha. `rawget` e `rawset` saltano i metametodi; usali dentro di essi per non far scattare se stessi:

```lua
local defaults = {host = "localhost", port = 8080}
local config = setmetatable({port = 9000}, {__index = defaults})
config.port --> 9000
config.host --> "localhost"
rawget(config, "host") --> nil

local settings = setmetatable({mode = "fast"}, {
  __newindex = function(t, key, value) error("unknown setting: " .. key, 2) end,
})
settings.mode = "slow"
local ok, err = pcall(function() settings.speed = 1 end)
err:match("unknown setting: speed") --> "unknown setting: speed"
```

## Operatori

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` e `__concat` definiscono gli operatori. `__lt` e `__le` definiscono `<` e `<=`, e richiedono che entrambi gli operandi siano tabelle. `__tostring` cambia `tostring` e `print`. `__call` rende una tabella richiamabile e riceve prima la tabella stessa:

```lua
local Point = {}
Point.__index = Point
Point.__add = function(a, b) return Point.new(a.x + b.x, a.y + b.y) end
Point.__lt = function(a, b) return a.x < b.x end
Point.__tostring = function(p) return ("(%d, %d)"):format(p.x, p.y) end
Point.__call = function(p, k) return p.x * k end

function Point.new(x, y)
  return setmetatable({x = x, y = y}, Point)
end

tostring(Point.new(3, 4) + Point.new(1, 1)) --> "(4, 5)"
Point.new(1, 0) < Point.new(2, 0) --> true
Point.new(3, 4)(2) --> 6
```

## Uguaglianza

`__eq` viene eseguito per `==` solo quando entrambi gli operandi sono tabelle e entrambe le metatabelle hanno la stessa funzione `__eq`. Il risultato viene convertito in booleano. Altrimenti `==` confronta per riferimento:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protezione e tabelle deboli

Un campo `__metatable` è ciò che `getmetatable` restituisce, e `setmetatable` poi solleva un errore. Un campo `__mode` rende la tabella debole: `"k"` per le chiavi, `"v"` per i valori, `"kv"` per entrambi. Un riferimento debole non mantiene in vita una tabella; stringhe, numeri e booleani non vengono mai rimossi:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## Ciò che Lua 5.1 non supporta

- `__len` su una tabella viene ignorato: `#t` conta la tabella stessa. Funziona solo per gli userdata.
- `__gc` funziona solo per gli userdata.
- `__pairs` non esiste: `pairs` usa sempre `next`.
- `__eq`, `__lt` e `__le` non vengono mai eseguiti per operandi di tipi diversi.

## Classi ed ereditarietà

Una classe è una tabella che contiene i metodi ed è il proprio `__index`. Il costruttore dà a una tabella nuova la classe come metatabella, e `p:method()` passa `p` come `self`. Per una sottoclasse, rendi il genitore `__index` della sottoclasse: un metodo che la sottoclasse non ha viene trovato nel genitore, e un metodo della sottoclasse può chiamare direttamente quello del genitore:

```lua
local Animal = {}
Animal.__index = Animal

function Animal.new(name)
  return setmetatable({name = name}, Animal)
end

function Animal:speak() return self.name .. " makes a sound" end
function Animal:sleep() return self.name .. " sleeps" end

local Dog = setmetatable({}, {__index = Animal})
Dog.__index = Dog

function Dog.new(name)
  return setmetatable(Animal.new(name), Dog)
end

function Dog:speak() return Animal.speak(self) .. ": woof" end

local rex = Dog.new("Rex")
rex:speak() --> "Rex makes a sound: woof"
rex:sleep() --> "Rex sleeps"
rawget(rex, "sleep") --> nil
```

[`@std.class`](../std/data.md) costruisce classi con ereditarietà, chiamate a `super` e campi tipizzati, così non devi scriverle a mano.

Avanti: [Coroutine](coroutines.md).
