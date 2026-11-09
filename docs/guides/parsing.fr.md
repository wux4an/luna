---
title: Analyser du texte
order: 200
---

# Analyser du texte

Luna dispose de quatre outils pour trouver du texte, et chacun convient à un travail différent. Les fonctions de chaîne de Lua trouvent des motifs simples. [`@std.pattern`] trouve des motifs glob pour les noms de fichiers. [`@std.regex`] exécute des expressions régulières avec PCRE2. [`@std.peg`] construit des analyseurs à partir de règles. Pour des données dans un format connu, [`@std.csv`] et [`@std.markdown`] analysent des documents entiers. Ce guide montre chacun avec un court exemple.

## Trouver des motifs simples avec les fonctions de chaîne

`string.match` et `string.gsub` de Lua lisent un motif simple. Un motif Lua n'est pas une expression régulière : il n'a pas d'alternatives, et `%` échappe ses caractères spéciaux :

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Utilisez les fonctions de Lua pour des formes courtes et fixes, comme une clé et une valeur. Utilisez [`@std.regex`] pour les alternatives, les parties optionnelles et les classes Unicode.

## Trouver des noms de fichiers avec des globs

[`pattern.match`] dit si un chemin correspond à un glob. `*` correspond à n'importe quels caractères dans un seul nom, `**` correspond à n'importe quel nombre de dossiers, et `{a,b}` correspond à l'une des alternatives :

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] garde les noms d'une liste qui correspondent. Les mêmes règles de glob s'appliquent à [`fs.glob`] et à [`@std.embed`].

## Trouver du texte avec une expression régulière

[`regex.test`] dit si un motif correspond. [`regex.match`] renvoie la première correspondance. L'index `0` contient la correspondance entière, les groupes sont à `1` et au-delà, et un groupe nommé est aussi accessible par son nom :

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analyse un motif une seule fois et renvoie un objet avec les mêmes méthodes. Gardez l'objet quand un programme utilise le motif de nombreuses fois. [`regex.gsub`] remplace les correspondances, et son remplacement peut être une fonction qui reçoit chaque correspondance :

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Construire un analyseur à partir de règles

[`@std.peg`] est LPeg, une bibliothèque d'expressions d'analyse. Une règle est une valeur, et les règles se combinent avec `*` (en séquence), `+` (en choix) et `^` (en répétition). `peg.C` capture le texte que la règle correspond :

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Lire du CSV

[`csv.decode`] renvoie les lignes d'un texte CSV sous forme de listes. Avec `header = true`, la première ligne nomme les champs, et chaque ligne est une table avec ces noms :

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] fait l'inverse. Il met entre guillemets un champ qui contient une virgule, un guillemet ou un saut de ligne.

## Lire du Markdown

[`markdown.to_html`] convertit du Markdown en HTML. [`markdown.parse`] renvoie un arbre syntaxique, que vous pouvez modifier avant de l'afficher :

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## Ce qui peut mal tourner

- Un motif Lua que vous croyiez équivalent à une expression régulière trouve moins que prévu. Passez à [`@std.regex`].
- [`regex.match`] lève une erreur pour un motif invalide quand vous appelez la fonction du module. Compilez d'abord le motif avec [`regex.compile`] pour le vérifier, et lisez le message.
- Un champ entre guillemets qui n'est pas fermé donne `nil`, un message et le code `invalid`. Un guillemet à l'intérieur d'un champ entre guillemets s'écrit deux fois, comme dans `"say ""hi"""`.

## Voir aussi

- [Lire les fichiers de configuration](settings.md) : les formats structurés que luna lit.
- [Afficher du texte et du HTML](templates.md) : l'autre sens, des données vers le texte.
