---
title: Trampas de Lua 5.1
order: 110
---

# Trampas de Lua 5.1

Al terminar esta página conocerás las diferencias con otros lenguajes, y con versiones posteriores de Lua, que más tiempo hacen perder. Cada trampa tiene la sorpresa, un ejemplo y la solución. La mayoría viene de Lua 5.1 en sí, no de luna.

## Las listas empiezan en 1

El índice 0 es una clave normal que no contiene nada. Recorre con `for i = 1, #t` y añade con `t[#t + 1] = value`. `#` no está definido para una lista con huecos: mira [Tablas](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Cero y la cadena vacía son verdaderos

Solo `nil` y `false` son falsos. Escribe la comparación que quieres: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Distinto es `~=`

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Un punto no es dos puntos

`s:upper()` pasa `s` como primer argumento; `s.upper()` no pasa nada.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## Un error de tecleo crea una global

Asignar a un nombre no declarado crea una global, y leer una da `nil`. Escribe `local` en cada variable. Para detectar lo demás, da a `_G` una metatabla que lance un error con un nombre que falta (este bloque la quita al final):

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

## Todo número es de punto flotante

Los enteros por encima de 2^53 pierden cifras, `tostring` muestra 14, y las fracciones decimales no son exactas. Imprime un número entero completo con `%.0f`, compara flotantes con una tolerancia, y usa [`@std.int64`](../std/text.md) para enteros exactos:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## No existen la división entera ni los operadores de bits

No existen `//` ni los operadores `&`, `|`, `~`, `<<` ni `>>`, y tampoco `goto` ni `continue` ([Control de flujo](control.md) tiene los reemplazos). Usa `math.floor(a / b)` para la división entera y [`@std.bit`](../std/text.md) para bits. Este programa usa `&`:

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

## Comparar números y cadenas

`==` entre un número y una cadena es siempre `false`, y `<` lanza un error. Dos cadenas se comparan como texto. Convierte con `tonumber` o `tostring`.

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## `string.rep` no admite separador

Un tercer argumento se ignora sin avisar. Usa `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Faltan nombres de versiones posteriores

Leer un nombre que falta da `nil`, y llamarlo lanza un error.

| Lua posterior | En Lua 5.1 | Usa en su lugar |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | ninguno | `{n = select("#", ...), ...}` |
| módulo `utf8` | ninguno | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | ninguno | [`@std.int64`](../std/text.md) |
| `rawlen` | ninguno | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Módulos](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Algunos metamétodos no funcionan

`__len` se ignora en las tablas, y no existe `__pairs`. Mira [Metatablas y objetos](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Siguiente: [Construye un programa real](../projects/index.md), donde escribes programas reales.
