---
title: Pièges de Lua 5.1
order: 110
---

# Pièges de Lua 5.1

À la fin de cette page, vous connaissez les différences avec d'autres langages, et avec les versions ultérieures de Lua, qui font perdre le plus de temps. Chaque piège présente la surprise, un exemple et la correction. La plupart viennent de Lua 5.1 lui-même, et non de luna.

## Les listes commencent à 1

L'index 0 est une clé ordinaire qui ne contient rien. Bouclez avec `for i = 1, #t` et ajoutez avec `t[#t + 1] = value`. `#` n'est pas défini pour une liste avec des trous : voir [Tables](tables.md).

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## Zéro et la chaîne vide sont vrais

Seuls `nil` et `false` sont faux. Écrivez la comparaison que vous voulez : `if count == 0 then`.

```lua
local count = 0
if count then count = "still true" end
count --> "still true"
```

## Différent s'écrit ~=

```lua
assert(loadstring("return 1 != 2")) --> error: near '!'
1 ~= 2 --> true
```

## Le point n'est pas le deux-points

`s:upper()` passe `s` en premier argument ; `s.upper()` ne passe rien.

```lua
local s = "lua"
s:upper() --> "LUA"
s.upper() --> error: bad argument #1 to 'upper'
```

## Une faute de frappe crée une globale

Affecter un nom non déclaré crée une globale, et lire un nom absent donne `nil`. Écrivez `local` pour chaque variable. Pour attraper le reste, donnez à `_G` une métatable qui lève une erreur pour un nom absent (ce bloc la retire à la fin) :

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

## Chaque nombre est un flottant double précision

Les entiers au-delà de 2^53 perdent des chiffres, `tostring` en affiche 14, et les fractions décimales ne sont pas exactes. Affichez un nombre entier en entier avec `%.0f`, comparez les flottants avec une tolérance, et utilisez [`@std.int64`](../std/text.md) pour des entiers exacts :

```lua
2^53 + 1 == 2^53 --> true
tostring(1e14) --> "1e+14"
string.format("%.0f", 2^53) --> "9007199254740992"
0.1 + 0.7 == 0.8 --> false
math.abs((0.1 + 0.7) - 0.8) < 1e-9 --> true
```

## La division entière et les opérateurs de bits n'existent pas

Il n'y a ni `//`, ni `&`, `|`, `~`, `<<` ou `>>`, ni `goto` ou `continue` ([Structures de contrôle](control.md) donne les équivalents). Utilisez `math.floor(a / b)` pour la division entière et [`@std.bit`](../std/text.md) pour les bits. Ce programme utilise `&` :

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

## Comparer des nombres et des chaînes

`==` entre un nombre et une chaîne vaut toujours `false`, et `<` lève une erreur. Deux chaînes se comparent comme du texte. Convertissez avec `tonumber` ou `tostring`.

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
"10" < "9" --> true
```

## `string.rep` ne prend pas de séparateur

Un troisième argument est ignoré sans avertissement. Utilisez `table.concat` :

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({"ab", "ab", "ab"}, "-") --> "ab-ab-ab"
```

## Les noms des versions ultérieures sont absents

Lire un nom absent donne `nil`, et l'appeler lève une erreur.

| Lua ultérieur | Dans Lua 5.1 | À utiliser à la place |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | aucun | `{n = select("#", ...), ...}` |
| module `utf8` | aucun | [`@std.utf8`](../std/text.md) |
| `math.type`, `math.tointeger` | aucun | [`@std.int64`](../std/text.md) |
| `rawlen` | aucun | `#` |
| `_ENV` | `setfenv`, `getfenv` | [Modules](modules.md) |
| `load(text)` | `loadstring(text)` | `loadstring` |
| `\x41`, `\z`, `\u{41}` | `\65` | `string.char` |

```lua
table.unpack --> nil
utf8 --> nil
_ENV --> nil
type(unpack) --> "function"
```

## Certaines métaméthodes ne fonctionnent pas

`__len` est ignoré sur les tables, et il n'y a pas de `__pairs`. Voir [Métatables et objets](objects.md).

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

Suite : [Projets](../projects/index.md), où vous construisez de vrais programmes.
