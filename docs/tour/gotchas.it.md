---
title: Trappole di Lua 5.1
order: 110
---

# Trappole di Lua 5.1

Alla fine di questa pagina conosci le differenze rispetto ad altri linguaggi, e rispetto alle versioni successive di Lua, che fanno perdere più tempo alle persone. Ogni trappola ha la sorpresa, un esempio e la soluzione. La maggior parte viene da Lua 5.1 stesso, non da luna.

## Gli array partono da 1

L'indice 0 è una chiave ordinaria che non contiene nulla. Scorri con `for i = 1, #t` e aggiungi con `t[#t + 1] = value`. `#` non è definito per un array con buchi: vedi [Tabelle](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Zero e la stringa vuota sono veri

Solo `nil` e `false` sono falsi. Scrivi il confronto che intendi: `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Diverso è ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Un punto non è i due punti

`s:upper()` passa `s` come primo argomento; `s.upper()` non passa nulla.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## Un refuso crea una globale

Assegnare a un nome non dichiarato crea una globale, e leggerne una dà `nil`. Scrivi `local` per ogni variabile. Per catturare il resto, dai a `_G` una metatabella che solleva un errore quando manca un nome (questo blocco la rimuove alla fine):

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

## Ogni numero è un double

Gli interi sopra 2^53 perdono cifre, `tostring` ne mostra 14, e le frazioni decimali non sono esatte. Stampa un intero per intero con `%.0f`, confronta i float con una tolleranza, e usa [`@std.int64`](../std/text.md) per gli interi esatti:

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## Divisione intera e operatori bit a bit non esistono

Non ci sono `//` né `&`, `|`, `~`, `<<` o `>>`, e neanche `goto` o `continue` ([Controllo di flusso e cicli](control.md) contiene le alternative). Per la divisione intera usa `math.floor(a / b)`, e per i bit [`@std.bit`](../std/text.md). Questo programma usa `&`:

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

## Confrontare numeri e stringhe

`==` tra un numero e una stringa è sempre `false`, e `<` solleva un errore. Due stringhe si confrontano come testo. Converti con `tonumber` o `tostring`.

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## string.rep non accetta un separatore

Un terzo argomento viene ignorato senza avvisi. Usa `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Mancano nomi delle versioni successive

Leggere un nome mancante dà `nil`, e chiamarlo solleva un errore.

| Lua successivo | In Lua 5.1 | Da usare invece |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | nessuno | `{n = select("#", ...), ...}` |
| modulo `utf8` | nessuno | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | nessuno | [`@std.int64`](../std/text.md) |
| `rawlen` | nessuno | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Moduli](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Alcuni metametodi non funzionano

`__len` viene ignorato sulle tabelle, e non esiste `__pairs`. Vedi [Metatabelle e oggetti](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Avanti: [Progetti](../projects/index.md), dove costruisci programmi veri.
