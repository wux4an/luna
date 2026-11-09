---
title: Valori e stringhe
order: 10
---

# Valori e stringhe

Lua ha otto tipi di valore. Ne usi sei più spesso:

| Tipo | Esempi |
|---|---|
| `nil` | il valore di una variabile o di un campo che non contiene nulla |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

La funzione `type` dice quale tipo ha un valore:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Numeri

Lua 5.1 ha un solo tipo di numero. Ogni numero è un valore in virgola mobile a 64 bit, quindi gli interi sono esatti solo fino a 2^53. La pagina [Trappole di Lua 5.1](gotchas.md) spiega che cosa significa, e [`@std.int64`] dà interi esatti.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Stringhe

Una stringa è una sequenza di byte. Le stringhe non cambiano: ogni operazione restituisce una stringa diversa. Unisci le stringhe con `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

L'operatore `#` conta i byte, non i caratteri. La lettera `é` occupa due byte in UTF-8, quindi `#"héllo"` vale 6. Usa [`@std.utf8`] per contare i caratteri.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Una stringa lunga tra doppie parentesi quadre non ha sequenze di escape. Il backslash resta un backslash:

```lua
[[C:\temp]] --> "C:\\temp"
```

Per formattare numeri e testo, usa `string.format`, oppure il metodo `:format` su una stringa:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversioni

Lua converte una stringa in numero nelle operazioni aritmetiche, e un numero in stringa con `..`. Le altre conversioni sono esplicite:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` restituisce `nil` quando il testo non è un numero.

## Vero e falso

Solo `nil` e `false` sono falsi. Lo zero e la stringa vuota sono veri. L'operatore `or` restituisce il suo primo valore vero, quindi fornisce un valore predefinito:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Confronti

`==` confronta valori dello stesso tipo. Una stringa e un numero non sono mai uguali, anche quando sembrano uguali:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Avanti: [Tabelle](tables.md).
