---
title: Trampes de Lua 5.1
order: 90
---

# Trampes de Lua 5.1

Aquestes són les diferències respecte d'altres llenguatges, i respecte de les versions posteriors de Lua, que més temps fan perdre a la gent. Cada una té un exemple. La majoria venen de Lua 5.1 mateix, no de luna.

## Les llistes comencen a 1

El primer element d'una llista és a l'índex 1. L'índex 0 és una clau normal que no conté res:

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## La longitud d'una taula amb forats

`#` compta una llista. Després de posar el darrer element a `nil`, la longitud es redueix:

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua no defineix la longitud d'una taula amb un `nil` al mig. El resultat pot ser qualsevol frontera de la taula: una posició que té un valor i és seguida per `nil`. Mantingueu les llistes sense forats, o guardeu el recompte en un camp propi.

## Tots els nombres són dobles

Tots els nombres són valors de coma flotant de 64 bits. Els enters per sobre de 2^53 perden els darrers dígits, i `print` mostra 14 dígits:

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Quan necessiteu enters exactes, useu [`@std.int64`].

## Els operadors de bits i la divisió entera no existeixen

Lua 5.1 no té els operadors `&`, `|`, `~`, `<<` ni `>>`, ni `//`. Useu les funcions de [`@std.bit`] per als bits, i `math.floor(a / b)` per a la divisió entera. Aquest programa usa `&`:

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

## goto i continue

Lua 5.1 no té la sentència `goto` ni `continue`. `goto` és un nom normal, així que `local goto = 1` és legal. Useu un `if` al voltant de la resta del cos del bucle, com mostra [Flux de control i bucles](control.md).

## Comparacions entre nombres i cadenes

`==` entre un nombre i una cadena és sempre `false`. Els operadors d'ordre `<` i `<=` llancen un error per a aquest parell:

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Convertiu primer un dels dos costats amb `tonumber` o `tostring`.

## Els patrons no són expressions regulars

Els patrons de `string.find`, `match` i `gsub` tenen classes com `%d` i `%a`. No tenen alternança, així que `|` és un caràcter normal:

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Per a expressions regulars, useu [`@std.regex`], que és PCRE2.

## string.rep no accepta separador

El segon argument de `string.rep` és el recompte. Un separador s'ignora sense avisar. Construïu el text unit amb `table.concat`:

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Funcions que no existeixen

Algunes funcions de les versions posteriors de Lua no hi són, i algunes tenen altres noms:

| Lua posterior | A Lua 5.1 | Useu en canvi |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | cap | `{...}` amb `select("#", ...)` |
| biblioteca `utf8` | cap | [`@std.utf8`] |
| `coroutine.close` | cap | cap: una corrutina acaba quan retorna la seva funció |

## El metamètode de longitud només funciona amb userdata

Lua 5.1 ignora `__len` en una taula. L'operador `#` continua comptant la part de llista de la taula:

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## La directiva %d talla la part fraccionària

`%d` formata un enter. Una part fraccionària es talla sense error:

```lua
string.format("%d", 3.5) --> "3"
```

Useu `%.2f` o `%g` quan vulgueu la part fraccionària.

Següent: [Projectes](../projects/index.md), on construïu programes reals.
