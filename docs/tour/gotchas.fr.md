---
title: Pièges de Lua 5.1
order: 90
---

# Pièges de Lua 5.1

Ce sont les différences avec d'autres langages, et avec les versions plus récentes de Lua, qui font perdre le plus de temps. Chacune a un exemple. La plupart viennent de Lua 5.1 lui-même, et non de luna.

## Les listes commencent à 1

Le premier élément d'une liste est à l'index 1. L'index 0 est une clé ordinaire qui ne contient rien :

```lua
local t = {"a"}
t[0] --> nil
t[1] --> "a"
```

## La longueur d'une table avec des trous

`#` compte une liste. Après avoir mis le dernier élément à `nil`, la longueur diminue :

```lua
local t = {1, 2, 3}
t[3] = nil
#t --> 2
```

Lua ne définit pas la longueur d'une table qui contient un `nil` au milieu. Le résultat peut être n'importe quelle frontière de la table : une position qui contient une valeur et qui est suivie de `nil`. Gardez les listes sans trous, ou gardez le compte dans un champ à vous.

## Chaque nombre est un double

Tous les nombres sont des valeurs à virgule flottante de 64 bits. Les entiers au-delà de 2^53 perdent leurs derniers chiffres, et `print` affiche 14 chiffres :

```lua
2^53 + 1 == 2^53 --> true
tostring(2^53) --> "9.007199254741e+15"
```

Quand vous avez besoin d'entiers exacts, utilisez [`@std.int64`].

## Les opérateurs binaires et la division entière n'existent pas

Lua 5.1 n'a ni les opérateurs `&`, `|`, `~`, `<<` ou `>>`, ni `//`. Utilisez les fonctions de [`@std.bit`] pour les bits, et `math.floor(a / b)` pour la division entière. Ce programme utilise `&` :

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

## goto et continue

Lua 5.1 n'a ni instruction `goto` ni `continue`. `goto` est un nom ordinaire, donc `local goto = 1` est valide. Utilisez un `if` autour du reste du corps de la boucle, comme le montre [Structures de contrôle et boucles](control.md).

## Comparaisons entre nombres et chaînes

`==` entre un nombre et une chaîne vaut toujours `false`. Les opérateurs d'ordre `<` et `<=` lèvent une erreur pour cette paire :

```lua
"10" == 10 --> false
1 < "2" --> error: attempt to compare number with string
```

Convertissez d'abord un côté avec `tonumber` ou `tostring`.

## Les motifs ne sont pas des expressions régulières

Les motifs de `string.find`, `match` et `gsub` ont des classes comme `%d` et `%a`. Ils n'ont pas d'alternative, donc `|` est un caractère ordinaire :

```lua
string.find("dog", "cat|dog") --> nil
("a1b22"):match("%d+") --> "1"
```

Pour les expressions régulières, utilisez [`@std.regex`], qui est PCRE2.

## string.rep ne prend pas de séparateur

Le second argument de `string.rep` est le nombre de répétitions. Un séparateur est ignoré sans avertissement. Construisez plutôt le texte joint avec `table.concat` :

```lua
("ab"):rep(3, "-") --> "ababab"
table.concat({ "ab", "ab", "ab" }, "-") --> "ab-ab-ab"
```

## Fonctions qui n'existent pas

Certaines fonctions des versions plus récentes de Lua manquent ici, et certaines ont d'autres noms :

| Lua plus récent | Dans Lua 5.1 | À utiliser à la place |
|---|---|---|
| `table.unpack` | `unpack` | `unpack` |
| `table.pack` | aucune | `{...}` avec `select("#", ...)` |
| bibliothèque `utf8` | aucune | [`@std.utf8`] |
| `coroutine.close` | aucune | aucune : une coroutine se termine quand sa fonction rend la main |

## La métaméthode de longueur ne marche que pour les userdata

Lua 5.1 ignore `__len` sur une table. L'opérateur `#` compte toujours la partie liste de la table :

```lua
#setmetatable({}, {__len = function() return 42 end}) --> 0
```

## La directive %d coupe la partie décimale

`%d` formate un entier. Une partie décimale est coupée sans erreur :

```lua
string.format("%d", 3.5) --> "3"
```

Utilisez `%.2f` ou `%g` quand vous voulez la partie décimale.

Suite : [Projets](../projects/index.md), où vous créez de vrais programmes.
