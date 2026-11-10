---
title: Chaînes et motifs
order: 60
---

# Chaînes et motifs

À la fin de cette page, vous savez utiliser le module `string`, mettre du texte en forme, et chercher et remplacer avec les motifs de Lua. Les chaînes ont une métatable, donc `s:upper()` équivaut à `string.upper(s)`. Une chaîne littérale a besoin de parenthèses : `("ab"):rep(3)`.

## Fonctions de base

Les positions commencent à 1, et une position négative compte depuis la fin. `sub(i, j)` inclut les deux bornes :

```lua
local s = "hello"
s:sub(2, 4) --> "ell"
s:sub(-3) --> "llo"
s:upper() --> "HELLO"
s:reverse() --> "olleh"
("ab"):rep(3) --> "ababab"
("abc"):byte(1, -1) --> 97, 98, 99
string.char(72, 105) --> "Hi"
```

## Mise en forme

`string.format` fonctionne comme le `printf` du C. `%d` tronque la partie décimale. `%s` accepte les chaînes et les nombres, et lève une erreur pour `nil` et les tables, donc enveloppez-les dans `tostring`. `%q` écrit une chaîne sous forme de code Lua :

```lua
("%5.2f"):format(3.14159) --> " 3.14"
("%03d"):format(7) --> "007"
("%x"):format(255) --> "ff"
("%-6s|"):format("ada") --> "ada   |"
("%q"):format('say "hi"') --> '"say \\"hi\\""'
("%s"):format(nil) --> error: string expected, got nil
```

## Chercher du texte

`find(pattern, init, plain)` renvoie la première et la dernière position de la première correspondance, ou `nil`. Avec `plain` à vrai, il n'interprète aucun motif. `match` renvoie le texte correspondant, ou les captures :

```lua
("hello world"):find("wor") --> 7, 9
("a.b"):find(".", 1, true) --> 2, 2
("config.toml"):match("%.(%w+)$") --> "toml"
("2026-11-02"):match("^(%d+)-(%d+)-(%d+)$") --> "2026", "11", "02"
```

## Classes de caractères

| Classe | Correspond à | Complément |
|---|---|---|
| `.` | n'importe quel caractère | |
| `%a` | lettre | `%A` |
| `%d` | chiffre | `%D` |
| `%l` `%u` | lettre minuscule, majuscule | `%L` `%U` |
| `%s` | espace blanc | `%S` |
| `%w` | lettre ou chiffre | `%W` |
| `%p` | ponctuation | `%P` |
| `%c` | caractère de contrôle | `%C` |
| `%x` | chiffre hexadécimal | `%X` |

Un `%` devant un caractère qui n'est pas une lettre correspond à ce caractère : `%.` est un point, `%%` un signe de pourcentage. Un ensemble `[...]` correspond à un caractère de la liste, avec des intervalles et des classes. `[^...]` correspond à tout autre caractère :

```lua
("ada42"):match("%d+") --> "42"
("0xFF"):match("^0x(%x+)$") --> "FF"
("a-b_c"):match("[%w_]+") --> "a"
("a-b_c"):match("[^-]+") --> "a"
```

## Répétition, ancres et captures

Un quantificateur s'applique à une seule classe ou un seul ensemble, jamais à un groupe : `*` (zéro ou plus), `+` (un ou plus), `-` (zéro ou plus, le moins possible) et `?` (zéro ou un). `^` ancre au début et `$` à la fin. `()` capture, et `()` vide capture une position :

```lua
("<b>bold</b>"):match("<(.*)>") --> "b>bold</b"
("<b>bold</b>"):match("<(.-)>") --> "b"
("  padded  "):match("^%s*(.-)%s*$") --> "padded"
("hello"):match("()ll()") --> 3, 5
```

Deux éléments de plus : `%bxy` correspond à une paire équilibrée, et `%f[set]` est une frontière, l'endroit où le caractère précédent n'appartient pas à `set` et où le suivant y appartient (cela fonctionne en Lua 5.1, mais le manuel ne le documente pas) :

```lua
("f(a(b)c) + g(d)"):match("%b()") --> "(a(b)c)"
("the cat concat"):gsub("%f[%a]cat%f[%A]", "dog") --> "the dog concat", 1
```

## Itérer et remplacer

`gmatch` renvoie un itérateur sur les correspondances (les captures, ou la correspondance entière). `gsub(pattern, replacement, max)` renvoie la chaîne et le nombre de remplacements. Dans une chaîne de remplacement, `%1` à `%9` insèrent les captures, `%0` la correspondance entière et `%%` un signe de pourcentage. Une table est consultée avec la première capture, et une fonction est appelée avec les captures ; `nil` ou `false` conserve la correspondance :

```lua
local found = {}
for key, value in ("a=1, b=2"):gmatch("(%w+)=(%w+)") do
  found[#found + 1] = key .. ":" .. value
end
table.concat(found, " ") --> "a:1 b:2"

("hello world"):gsub("(%w+) (%w+)", "%2 %1") --> "world hello", 1
("$name is $age"):gsub("%$(%w+)", {name = "ada", age = 36}) --> "ada is 36", 2
("a1b2"):gsub("%d", function(d) return d * 2 end) --> "a2b4", 2
```

## Les motifs ne sont pas des expressions régulières

Les motifs n'ont ni alternative, ni groupes répétés, ni `{n,m}`. Un `|` est un caractère ordinaire :

```lua
("dog"):find("cat|dog") --> nil
```

Pour les expressions régulières, utilisez [`@std.regex`](../std/text.md) (PCRE2). Pour les grammaires, utilisez [`@std.peg`](../std/text.md).

## Assembler une longue chaîne

Chaque `..` copie les deux côtés, donc ajouter du texte dans une boucle devient lent. Rassemblez les morceaux dans une table et joignez-les une seule fois :

```lua
local lines = {}
for i = 1, 3 do lines[#lines + 1] = ("line %d"):format(i) end
table.concat(lines, "\n") --> "line 1\nline 2\nline 3"
```

Suite : [Erreurs](errors.md).
