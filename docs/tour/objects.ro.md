---
title: Metatabele și obiectele
order: 90
---

# Metatabele și obiectele

Până la finalul paginii poți schimba comportamentul tabelelor cu metatabele și poți scrie clase cu moștenire. Lua nu are clase: un tabel cu o metatabelă este suficient ca să creezi obiecte.

## Metatabele

O metatabelă este un tabel ale cărui câmpuri, metametodele, Lua le citește când o operație are nevoie de ele. `setmetatable(t, mt)` o setează și returnează `t`. `getmetatable(t)` o citește. Mai multe tabele pot avea aceeași metatabelă:

```lua
local t = {}
local mt = {}
setmetatable(t, mt) == t --> true
getmetatable(t) == mt --> true
```

## Index și newindex

Când citești o cheie pe care tabelul nu o are, Lua folosește `__index` din metatabelă: un tabel din care să citească, sau o funcție apelată cu tabelul și cheia. `__newindex` rulează când atribui unei chei pe care tabelul nu o are. `rawget` și `rawset` ocolesc metametodele; folosește-le în interiorul uneia, ca să nu se declanșeze singură:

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

`__add`, `__sub`, `__mul`, `__div`, `__mod`, `__pow`, `__unm` și `__concat` definesc operatorii. `__lt` și `__le` definesc `<` și `<=`, și au nevoie ca ambii operanzi să fie tabele. `__tostring` schimbă `tostring` și `print`. `__call` face un tabel apelabil și primește tabelul întâi:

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

## Egalitate

`__eq` rulează pentru `==` doar când ambii operanzi sunt tabele și ambele metatabele au aceeași funcție `__eq`. Rezultatul este convertit la boolean. În rest, `==` compară prin referință:

```lua
local function same_id(a, b) return a.id == b.id end
local first = setmetatable({id = 7}, {__eq = same_id})
local second = setmetatable({id = 7}, {__eq = same_id})
local third = setmetatable({id = 7}, {__eq = function(a, b) return a.id == b.id end})

first == second --> true
first == third --> false
```

## Protecție și tabele slabe

Un câmp `__metatable` este ce returnează `getmetatable`, iar `setmetatable` ridică apoi o eroare. Un câmp `__mode` face un tabel slab: `"k"` pentru chei, `"v"` pentru valori, `"kv"` pentru ambele. O referință slabă nu ține un tabel în viață; șirurile, numerele și booleenii nu sunt niciodată șterse:

```lua
local locked = setmetatable({}, {__metatable = "locked"})
getmetatable(locked) --> "locked"
setmetatable(locked, {}) --> error: cannot change a protected metatable

local cache = setmetatable({}, {__mode = "v"})
cache.report = {rows = 1000}
collectgarbage()
cache.report --> nil
```

## Ce nu suportă Lua 5.1

- `__len` pe un tabel este ignorat: `#t` numără chiar tabelul. Funcționează doar pentru userdata.
- `__gc` funcționează doar pentru userdata.
- `__pairs` nu există: `pairs` folosește întotdeauna `next`.
- `__eq`, `__lt` și `__le` nu rulează niciodată pentru operanzi de tipuri diferite.

## Clase și moștenire

O clasă este un tabel care ține metodele și este propriul ei `__index`. Constructorul dă unui tabel nou clasa ca metatabelă, iar `p:method()` transmite `p` ca `self`. Pentru o subclasă, fă părintele `__index` al subclasei: o metodă pe care subclasa nu o are este găsită în părinte, iar o metodă a subclasei poate apela direct metoda părintelui:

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

[`@std.class`](../std/data.md) creează clase cu moștenire, apeluri `super` și câmpuri tipizate, deci nu le scrii de mână.

Urmează: [Corutine](coroutines.md).
