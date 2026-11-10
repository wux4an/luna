---
title: Variabile, domeniu și operatori
order: 20
---

# Variabile, domeniu și operatori

Până la finalul paginii știi unde trăiește o variabilă, cum funcționează atribuirea și ce face fiecare operator.

## Variabile locale și globale

O variabilă este globală, dacă nu o declari cu `local`. O variabilă globală trăiește în tabelul `_G`. O variabilă locală trăiește doar în blocul ei și este mai rapidă. Declară fiecare variabilă cu `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocuri și umbrire

Un local este vizibil de la rândul de după declarare până la sfârșitul blocului său. Un bloc este corpul unei funcții, corpul unei instrucțiuni sau codul dintre `do` și `end`. Un local cu numele unei variabile exterioare o umbrește:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

În `local name = name .. "!"`, partea din dreapta se referă încă la `name` exterior.

## Atribuire multiplă

Lua evaluează toate expresiile din dreapta înainte să atribuie, deci o interschimbare nu are nevoie de o variabilă temporară. Valorile lipsă sunt `nil`, iar valorile în plus sunt ignorate:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

Ordinea atribuirilor în sine nu este definită. Nu scrie `i, t[i] = i + 1, 20`.

## Aritmetică

Operatorii sunt `+`, `-`, `*`, `/`, `%`, `^` și `-` unar. Toți lucrează pe numere în dublă precizie, iar `/` nu rotunjește niciodată. Restul `a % b` este `a - math.floor(a / b) * b`, deci are semnul lui `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparații

`==` și `~=` nu convertesc niciodată tipurile: valorile de tipuri diferite sunt diferite. Tabelele, funcțiile și corutinele sunt egale doar când sunt aceeași valoare în memorie. Operatorii de ordine lucrează pe două numere sau pe două șiruri și ridică o eroare pentru orice altă pereche:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Logică: and, or, not

`and` și `or` se opresc imediat ce rezultatul este cunoscut și returnează unul dintre operanzi. `a and b` returnează `a` dacă `a` este fals, altfel `b`. `a or b` returnează `a` dacă `a` este adevărat, altfel `b`. `not` returnează întotdeauna un boolean:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

Idiomul `x = x or default` setează o valoare implicită când `x` este `nil` sau `false`. Ternarul `cond and a or b` funcționează doar când `a` este adevărat; dacă `a` este `nil` sau `false`, obții `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Lungime și concatenare

`#` este lungimea unui șir în octeți sau a unei liste. `..` convertește numerele; scrie un spațiu după un număr, pentru că `5..` este un număr scris greșit:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedență

De la cea mai mică la cea mai mare:

| Operatori | Asociativitate |
|---|---|
| `or` | stânga |
| `and` | stânga |
| `<` `>` `<=` `>=` `~=` `==` | stânga |
| `..` | dreapta |
| `+` `-` | stânga |
| `*` `/` `%` | stânga |
| `not` `#` `-` (unar) | stânga |
| `^` | dreapta |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

Ultima linie este `(not 1) == 2`. Folosește paranteze când ai dubii.

Urmează: [Tabele](tables.md).
