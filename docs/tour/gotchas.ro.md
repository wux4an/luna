---
title: Capcanele Lua 5.1
order: 110
---

# Capcanele Lua 5.1

Până la finalul paginii știi diferențele față de alte limbaje și față de versiunile mai noi de Lua, care costă cel mai mult timp. Fiecare capcană are surpriza, un exemplu și remedierea. Majoritatea vin din Lua 5.1 în sine, nu din luna.

## Listele încep de la 1

Indexul 0 este o cheie obișnuită care nu ține nimic. Parcurge cu `for i = 1, #t` și adaugă cu `t[#t + 1] = value`. `#` nu este definit pentru o listă cu găuri: vezi [Tabele](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Zero și șirul gol sunt adevărate

Doar `nil` și `false` sunt false. Scrie comparația pe care o vrei: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Diferit de este ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Punctul nu este două puncte

`s:upper()` transmite `s` ca primul argument; `s.upper()` nu transmite nimic.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## O greșeală de scriere face o globală

Atribuirea unui nume nedeclarat creează o globală, iar citirea uneia dă `nil`. Scrie `local` pentru fiecare variabilă. Ca să prinzi restul, dă lui `_G` o metatabelă care ridică o eroare la un nume lipsă (blocul acesta o elimină la final):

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

## Fiecare număr este în dublă precizie

Întregii de peste 2^53 pierd cifre, `tostring` arată 14 cifre, iar fracțiile zecimale nu sunt exacte. Afișează un număr întreg complet cu `%.0f`, compară numerele reale cu o toleranță și folosește [`@std.int64`](../std/text.md) pentru întregi exacți:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## Împărțirea întreagă și operatorii pe biți nu există

Nu există `//` și nici `&`, `|`, `~`, `<<` sau `>>`, și nici `goto` sau `continue` ([Controlul fluxului](control.md) are înlocuitorii). Folosește `math.floor(a / b)` pentru împărțire întreagă și [`@std.bit`](../std/text.md) pentru biți. Programul acesta folosește `&`:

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

## Compararea numerelor și șirurilor

`==` între un număr și un șir este întotdeauna `false`, iar `<` ridică o eroare. Două șiruri se compară ca text. Convertește cu `tonumber` sau `tostring`:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## string.rep nu primește separator

Un al treilea argument este ignorat în tăcere. Folosește `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Nume din versiuni mai noi lipsesc

Citirea unui nume lipsă dă `nil`, iar apelarea lui ridică o eroare.

| Lua mai nou | În Lua 5.1 | Folosește în schimb |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | niciunul | `{n = select("#", ...), ...}` |
| modulul `utf8` | niciunul | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | niciunul | [`@std.int64`](../std/text.md) |
| `rawlen` | niciunul | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Module și require](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Unele metametode nu funcționează

`__len` este ignorat pe tabele, iar `__pairs` nu există. Vezi [Metatabele și obiectele](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Urmează: [Proiecte](../projects/index.md), unde scrii programe reale.
