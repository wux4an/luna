---
title: Valeurs et types
order: 10
---

# Valeurs et types

À la fin de cette page, vous connaissez les types de Lua 5.1, ce qui est vrai, le comportement des nombres et le fonctionnement des chaînes.

## Les huit types

`type` renvoie le nom du type d'une valeur. Une variable n'a pas de type : c'est sa valeur qui en a un.

```lua
type(nil) --> "nil"
type(true) --> "boolean"
type(42) --> "number"
type("text") --> "string"
type({}) --> "table"
type(print) --> "function"
type(coroutine.create(function() end)) --> "thread"
type(io.stdout) --> "userdata"
```

Un `thread` est une coroutine, et `userdata` est une valeur créée par du code C, comme un fichier ouvert.

## Nil et booléens

`nil` est la valeur de ce qui n'existe pas : une variable non définie, un champ absent ou un argument manquant. Seuls `nil` et `false` valent faux. Toute autre valeur est vraie, y compris `0` et la chaîne vide :

```lua
local config = {port = 8080}
config.host --> nil
(0 and "zero is true") --> "zero is true"
(("") and "empty is true") --> "empty is true"
```

## Nombres

Lua 5.1 n'a qu'un seul type de nombre : un nombre à virgule flottante de 64 bits. Il n'y a pas d'entiers. Les nombres entiers sont exacts jusqu'à 2^53. Écrivez les nombres en décimal, avec un exposant, ou en hexadécimal :

```lua
3 == 3.0 --> true
2^53 + 1 == 2^53 --> true
1e3 --> 1000
0xff --> 255
```

Diviser par zéro ne lève pas d'erreur. Le résultat est l'infini, ou `NaN` (« not a number », soit « pas un nombre ») pour `0/0`. `NaN` est la seule valeur qui n'est pas égale à elle-même :

```lua
1 / 0 --> math.huge
0 / 0 ~= 0 / 0 --> true
```

## Chaînes

Une chaîne est une suite d'octets immuable. Aucune opération ne modifie une chaîne : chacune renvoie une autre chaîne. `#` compte des octets, pas des caractères :

```lua
#"Lua" --> 3
#"héllo" --> 6
```

La lettre `é` occupe deux octets en UTF-8. Utilisez [`@std.utf8`](../std/text.md) pour compter les caractères.

Écrivez une chaîne entre guillemets simples ou doubles. Les échappements commencent par une barre oblique inverse. `\65` est une valeur d'octet en décimal ; Lua 5.1 n'a ni `\x41` ni `\u{...}` :

```lua
"tab:\tend" --> "tab:\tend"
'it\'s' --> "it's"
"\65\66\67" --> "ABC"
```

Une chaîne entre crochets longs n'a pas d'échappement et peut couvrir plusieurs lignes. Lua supprime le saut de ligne qui suit immédiatement le crochet ouvrant. Ajoutez des signes `=` quand le texte contient `]]` :

```lua
[[C:\temp]] --> "C:\\temp"
[==[a]]b]==] --> "a]]b"
local poem = [[
first
second]]
poem --> "first\nsecond"
```

## Concaténation et conversions

`..` concatène des chaînes. Lua convertit une chaîne en nombre dans les calculs, et un nombre en chaîne avec `..`. Les comparaisons ne convertissent jamais :

```lua
"Lua " .. 5.1 --> "Lua 5.1"
"10" + 5 --> 15
10 .. 20 --> "1020"
"10" == 10 --> false
```

`tostring` et `tonumber` convertissent volontairement. `tonumber` renvoie `nil` quand le texte n'est pas un nombre. Un second argument donne la base, de 2 à 36 :

```lua
tonumber("0x1F") --> 31
tonumber("12abc") --> nil
tonumber("ff", 16) --> 255
tostring(12.5) --> "12.5"
```

## Affichage des nombres

`tostring` utilise 14 chiffres significatifs et écrit les nombres entiers sans point décimal :

```lua
tostring(10 / 2) --> "5"
tostring(0.1 + 0.2) --> "0.3"
tostring(1e15) --> "1e+15"
```

Suite : [Variables, portée et opérateurs](variables.md).
