---
title: Trampes de Lua 5.1
order: 110
---

# Trampes de Lua 5.1

Al final d'aquesta pàgina coneixeràs les diferències respecte d'altres llenguatges, i respecte de les versions posteriors de Lua, que més temps fan perdre. Cada trampa té la sorpresa, un exemple i la solució. La majoria venen de Lua 5.1 mateix, no de luna.

## Les llistes comencen a 1

L'índex 0 és una clau normal que no conté res. Fes bucles amb `for i = 1, #t` i afegeix amb `t[#t + 1] = value`. `#` no està definit per a una llista amb forats: consulta [Taules](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## El zero i la cadena buida són certs

Només `nil` i `false` són falsos. Escriu la comparació que vols dir: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Diferent és ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Un punt no és dos punts

`s:upper()` passa `s` com a primer argument; `s.upper()` no en passa cap.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## Un error tipogràfic crea una global

Assignar a un nom no declarat crea una global, i llegir-ne una dona `nil`. Escriu `local` per a cada variable. Per detectar la resta, dona a `_G` una metataula que llança un error quan falta un nom (aquest bloc la retira al final):

```lua
local total = 10
tota1 = total + 1
total --> 10

local ok, err = pcall(function()
  setmetatable(_G, {__index = function(_, name) error("undefined variable: " .. name, 2) end})
  return missing_name
end)
setmetatable(_G, nil)
err:match("undefined variable: missing_name") --> "undefined variable: missing_name"
```

## Tots els nombres són de coma flotant

Els nombres per sobre de 2^53 perden dígits, `tostring` en mostra 14, i les fraccions decimals no són exactes. Imprimeix un nombre enter complet amb `%.0f`, compara els flotants amb una tolerància, i usa [`@std.int64`](../std/text.md) per als enters exactes:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## No existeixen la divisió entera ni els operadors de bits

No hi ha `//` ni `&`, `|`, `~`, `<<` o `>>`, i tampoc no hi ha `goto` ni `continue` ([Flux de control i bucles](control.md) en té els substituts). Usa `math.floor(a / b)` per a la divisió entera i [`@std.bit`](../std/text.md) per als bits. Aquest programa usa `&`:

```sh
echo 'print(5 & 3)' > bits.lua
luna run bits.lua
```

```text
error[E0102]: ')' expected near '&'
  --> bits.lua:1:9
   |
 1 | print(5 & 3)
   |         ^
   |
   = note: `luna --explain E0102`
```

```lua
math.floor(-7 / 2) --> -4
```

## Comparar nombres i cadenes

`==` entre un nombre i una cadena és sempre `false`, i `<` llança un error. Dues cadenes es comparen com a text. Converteix amb `tonumber` o `tostring`:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## string.rep no admet separador

Un tercer argument s'ignora sense avisar. Usa `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Els noms de versions posteriors no hi són

Llegir un nom que falta dona `nil`, i cridar-lo llança un error.

| Lua posterior | A Lua 5.1 | Alternativa |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | cap | `{n = select("#", ...), ...}` |
| mòdul `utf8` | cap | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | cap | [`@std.int64`](../std/text.md) |
| `rawlen` | cap | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Mòduls](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Alguns metamètodes no funcionen

`__len` s'ignora en taules, i no hi ha `__pairs`. Consulta [Metataules i objectes](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Següent: [Projectes](../projects/index.md), on construiràs programes reals.
