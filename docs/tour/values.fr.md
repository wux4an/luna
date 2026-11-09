---
title: Valeurs et chaînes
order: 10
---

# Valeurs et chaînes

Lua a huit types de valeurs. Vous en utilisez six le plus souvent :

| Type | Exemples |
|---|---|
| `nil` | la valeur d'une variable ou d'un champ qui ne contient rien |
| `boolean` | `true`, `false` |
| `number` | `42`, `3.5`, `1e6`, `0xff` |
| `string` | `"text"`, `'text'`, `[[text]]` |
| `table` | `{1, 2, 3}`, `{name = "Ada"}` |
| `function` | `print`, `function(x) return x end` |

La fonction `type` vous dit quel type a une valeur :

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
```

## Nombres

Lua 5.1 n'a qu'un seul type de nombre. Chaque nombre est une valeur à virgule flottante de 64 bits, donc les entiers ne sont exacts que jusqu'à 2^53. La page [Pièges de Lua 5.1](gotchas.md) explique ce que cela implique, et [`@std.int64`] donne des entiers exacts.

```lua
42 / 8 --> 5.25
7 % 3 --> 1
2 ^ 10 --> 1024
1 / 3 .. "" --> "0.33333333333333"
```

## Chaînes

Une chaîne est une suite d'octets. Les chaînes ne changent pas : chaque opération renvoie une autre chaîne. Joignez des chaînes avec `..` :

```lua
"Lua " .. "5.1" --> "Lua 5.1"
"Lua " .. 5.1 --> "Lua 5.1"
("lua"):upper() --> "LUA"
("%s has %d items"):format("cart", 3) --> "cart has 3 items"
```

L'opérateur `#` compte des octets, pas des caractères. La lettre `é` occupe deux octets en UTF-8, donc `#"héllo"` vaut 6. Utilisez [`@std.utf8`] pour compter les caractères.

```lua
#"Lua" --> 3
#"héllo" --> 6
```

Une longue chaîne entre doubles crochets n'a pas d'échappements. Une barre oblique inverse reste une barre oblique inverse :

```lua
[[C:\temp]] --> "C:\\temp"
```

Pour formater des nombres et du texte, utilisez `string.format`, ou la méthode `:format` d'une chaîne :

```lua
string.format("%5.2f", 3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
```

## Conversions

Lua convertit une chaîne en nombre dans les calculs, et un nombre en chaîne avec `..`. Les autres conversions sont explicites :

```lua
"10" + 5 --> 15
10 .. "" --> "10"
tostring(12.0) --> "12"
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
```

`tonumber` renvoie `nil` quand le texte n'est pas un nombre.

## Vrai et faux

Seuls `nil` et `false` sont faux. Zéro et la chaîne vide sont vrais. L'opérateur `or` renvoie sa première valeur vraie, ce qui permet de donner une valeur par défaut :

```lua
(0 and "zero is true") --> "zero is true"
(nil or "default") --> "default"
```

## Comparaisons

`==` compare des valeurs du même type. Une chaîne et un nombre ne sont jamais égaux, même quand ils se ressemblent :

```lua
"10" == 10 --> false
"abc" < "abd" --> true
```

Suite : [Tables](tables.md).
