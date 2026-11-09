---
title: Valori și șiruri
order: 10
---

# Valori și șiruri

Lua are opt tipuri de valori. Tu folosești cel mai des șase dintre ele:

| Tip | Exemple |
|---|---|
| `nil` | valoarea unei variabile sau a unui câmp care nu are nimic în el |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

Funcția `type` îți spune ce tip are o valoare:

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Numere

Lua 5.1 are un singur tip de număr. Fiecare număr este o valoare în virgulă mobilă pe 64 de biți, deci numerele întregi sunt exacte doar până la 2^53. Pagina [Capcanele Lua 5.1](gotchas.md) explică ce înseamnă asta, iar [`@std.int64`] dă numere întregi exacte.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Șiruri

Un șir este o secvență de octeți. Șirurile nu se schimbă: fiecare operație întoarce alt șir. Unește șirurile cu `..`:

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

Operatorul `#` numără octeți, nu caractere. Litera `é` ocupă doi octeți în UTF-8, deci `#"héllo"` este 6. Folosește [`@std.utf8`] ca să numeri caractere.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Un șir lung între paranteze pătrate duble nu are escape-uri. Un backslash rămâne backslash:

```lua
[[C:\temp]] --> "C:\\temp"
```

Ca să formatezi numere și text, folosește `string.format`, sau metoda `:format` a unui șir:

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversii

Lua convertește un șir într-un număr în aritmetică, și un număr într-un șir în `..`. Celelalte conversii sunt explicite:

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` întoarce `nil` când textul nu este un număr.

## Adevărat și fals

Doar `nil` și `false` sunt false. Zero și șirul gol sunt adevărate. Operatorul `or` întoarce prima lui valoare adevărată, deci dă o valoare implicită:

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparații

`==` compară valori de același tip. Un șir și un număr nu sunt niciodată egale, chiar dacă arată la fel:

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Urmează: [Tabele](tables.md).
