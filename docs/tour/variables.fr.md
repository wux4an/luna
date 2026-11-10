---
title: Variables, portée et opérateurs
order: 20
---

# Variables, portée et opérateurs

À la fin de cette page, vous savez où vit une variable, comment fonctionne l'affectation et ce que fait chaque opérateur.

## Variables locales et globales

Une variable est globale, à moins que vous ne la déclariez avec `local`. Une globale vit dans la table `_G`. Une locale ne vit que dans son bloc et elle est plus rapide. Déclarez chaque variable avec `local` :

```lua
counter = 1
_G.counter --> 1
local limit = 10
_G.limit --> nil
```

## Blocs et masquage

Une locale est visible à partir de la ligne qui suit sa déclaration, jusqu'à la fin de son bloc. Un bloc est le corps d'une fonction, le corps d'une instruction, ou le code compris entre `do` et `end`. Une locale qui porte le nom d'une variable externe la masque :

```lua
local port = 8080
do
  local port = 9090
  assert(port == 9090)
end
port --> 8080
```

Dans `local name = name .. "!"`, la partie droite désigne toujours le `name` externe.

## Affectation multiple

Lua évalue toutes les expressions de droite avant d'affecter, donc un échange n'a pas besoin de variable temporaire. Les valeurs manquantes valent `nil`, et les valeurs en trop sont ignorées :

```lua
local a, b = 1, 2
a, b = b, a
a --> 2
b --> 1
local first, second, third = 1, 2
third --> nil
```

L'ordre des affectations elles-mêmes n'est pas défini. N'écrivez pas `i, t[i] = i + 1, 20`.

## Arithmétique

Les opérateurs sont `+`, `-`, `*`, `/`, `%`, `^` et le `-` unaire. Tous travaillent sur des flottants double précision, et `/` n'arrondit jamais. Le reste `a % b` vaut `a - math.floor(a / b) * b`, il a donc le signe de `b` :

```lua
7 / 2 --> 3.5
2 ^ 10 --> 1024
7 % 3 --> 1
-7 % 3 --> 2
7 % -3 --> -2
```

## Comparaison

`==` et `~=` ne convertissent jamais les types : des valeurs de types différents sont différentes. Les tables, les fonctions et les coroutines ne sont égales que lorsqu'il s'agit de la même valeur en mémoire. Les opérateurs d'ordre travaillent sur deux nombres ou deux chaînes, et lèvent une erreur pour toute autre paire :

```lua
1 == 1.0 --> true
{} == {} --> false
"10" < "9" --> true
1 < "2" --> error: attempt to compare number with string
{} < {} --> error: attempt to compare two table values
```

## Logique : and, or, not

`and` et `or` s'arrêtent dès que le résultat est connu, et renvoient l'un de leurs opérandes. `a and b` renvoie `a` si `a` est faux, sinon `b`. `a or b` renvoie `a` si `a` est vrai, sinon `b`. `not` renvoie toujours un booléen :

```lua
nil and 1 --> nil
false or "default" --> "default"
not 0 --> false
```

L'idiome `x = x or default` fixe une valeur par défaut quand `x` vaut `nil` ou `false`. L'opérateur ternaire `cond and a or b` ne fonctionne que si `a` est vrai ; si `a` vaut `nil` ou `false`, vous obtenez `b` :

```lua
local options
(options or {}).port --> nil
(true and "loud" or "quiet") --> "loud"
(true and false or "quiet") --> "quiet"
```

## Longueur et concaténation

`#` donne la longueur d'une chaîne en octets ou d'une liste. `..` convertit les nombres ; écrivez un espace après un nombre, car `5..` est un nombre mal formé :

```lua
#{10, 20, 30} --> 3
"v" .. 5 .. "." .. 1 --> "v5.1"
```

## Priorité des opérateurs

De la priorité la plus basse à la plus haute :

| Opérateurs | Associativité |
|---|---|
| `or` | gauche |
| `and` | gauche |
| `<` `>` `<=` `>=` `~=` `==` | gauche |
| `..` | droite |
| `+` `-` | gauche |
| `*` `/` `%` | gauche |
| `not` `#` `-` (unaire) | gauche |
| `^` | droite |

```lua
-2 ^ 2 --> -4
2 ^ 3 ^ 2 --> 512
not 1 == 2 --> false
```

La dernière ligne vaut `(not 1) == 2`. Mettez des parenthèses en cas de doute.

Suite : [Tables](tables.md).
