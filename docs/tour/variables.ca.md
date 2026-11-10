---
title: Variables, àmbit i operadors
order: 20
---

# Variables, àmbit i operadors

Al final d'aquesta pàgina sabràs on viu una variable, com funciona l'assignació i què fa cada operador.

## Variables globals i locals

Una variable és global tret que la declaris amb `local`. Una global viu a la taula `_G`. Una local viu només al seu bloc i és més ràpida. Declara totes les variables amb `local`:

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocs i ocultació

Una local és visible des de la línia següent a la seva declaració fins al final del seu bloc. Un bloc és el cos d'una funció, el cos d'una sentència, o el codi entre `do` i `end`. Una local amb el nom d'una variable exterior l'oculta:

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

A `local name = name .. "!"`, la part dreta encara fa referència al `name` exterior.

## Assignació múltiple

Lua avalua totes les expressions de la dreta abans d'assignar, així que un intercanvi no necessita variable temporal. Els valors que falten són `nil`, i els sobrants s'ignoren:

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

L'ordre de les assignacions en si no està definit. No escriguis `i, t[i] = i + 1, 20`.

## Aritmètica

Els operadors són `+`, `-`, `*`, `/`, `%`, `^` i el `-` unari. Tots treballen amb nombres de coma flotant, i `/` no arrodoneix mai. El residu `a % b` és `a - math.floor(a / b) * b`, així que té el signe de `b`:

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparació

`==` i `~=` no converteixen mai tipus: els valors de tipus diferent són diferents. Les taules, les funcions i les corrutines són iguals només quan són el mateix valor a la memòria. Els operadors d'ordre funcionen amb dos nombres o dues cadenes, i llancen un error per a qualsevol altre parell:

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Lògica: and, or, not

`and` i `or` s'aturen tan bon punt es coneix el resultat, i retornen un dels seus operands. `a and b` retorna `a` si `a` és fals, i si no, `b`. `a or b` retorna `a` si `a` és cert, i si no, `b`. `not` retorna sempre un booleà:

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

L'idioma `x = x or default` posa un valor per defecte quan `x` és `nil` o `false`. L'operador ternari `cond and a or b` només funciona si `a` és cert; si `a` és `nil` o `false`, en surt `b`:

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Longitud i concatenació

`#` és la longitud d'una cadena en bytes o d'una llista. `..` converteix els nombres; escriu un espai després d'un nombre, perquè `5..` és un nombre mal format:

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Precedència

De la més baixa a la més alta:

| Operadors | Associativitat |
|---|---|
| `or` | per l'esquerra |
| `and` | per l'esquerra |
| `<` `>` `<=` `>=` `~=` `==` | per l'esquerra |
| `..` | per la dreta |
| `+` `-` | per l'esquerra |
| `*` `/` `%` | per l'esquerra |
| `not` `#` `-` (unari) | per l'esquerra |
| `^` | per la dreta |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

La darrera línia és `(not 1) == 2`. Usa parèntesis quan tinguis dubtes.

Següent: [Taules](tables.md).
