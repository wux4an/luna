---
title: Afficher du texte et du HTML
order: 240
---

# Afficher du texte et du HTML

[`@std.template`] remplit un texte avec des données. Un gabarit est une chaîne avec des balises `<% %>` qui contiennent du code Lua. Sa balise de sortie, `<%= %>`, échappe la valeur pour le HTML, pour que le texte d'un utilisateur ne puisse pas ajouter une balise à la page. [`@std.html`] analyse et échappe le HTML pour les cas que le gabarit ne couvre pas.

## Remplir un gabarit avec des données

[`template.render`] compile un gabarit et le remplit avec une table de données. Une balise `<%= %>` écrit la valeur de son expression :

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Échapper les valeurs pour le HTML

`<%= %>` échappe les caractères `&`, `<`, `>`, `"` et `'`. Une valeur qui contient du balisage est écrite comme du texte, et non comme une balise :

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

N'utilisez `<%- %>` que pour une valeur que vous avez vous-même vérifiée. Il écrit la valeur sans l'échapper.

## Répéter une partie d'un gabarit

Le code dans `<% %>` s'exécute dans le gabarit. Une boucle répète le texte situé entre ses balises :

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compiler un gabarit une seule fois

Un programme qui affiche le même gabarit de nombreuses fois ne le compile qu'une fois. [`template.compile`] renvoie une fonction qui prend les données et renvoie le texte :

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Lire un gabarit depuis un fichier

[`template.compile_file`] lit un gabarit avec [`@std.fs`]. Un gabarit peut nommer un autre gabarit avec `include`, et les noms sont relatifs au fichier. Gardez les gabarits dans un dossier, et intégrez-les avec [`@std.embed`] quand le programme est livré sous forme de binaire.

## Analyser du HTML

[`html.parse`] lit un document HTML, et il n'échoue jamais : il corrige les balises non fermées dans le mauvais ordre, comme le fait un navigateur. [`html.escape`] échappe un texte pour une page HTML, et [`html.unescape`] transforme les entités HTML en caractères :

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## Ce qui peut mal tourner

- Un gabarit avec une balise non fermée donne `nil`, un message et un code. Lisez le message : il nomme la ligne du gabarit.
- Une balise `<%- %>` avec du texte d'utilisateur laisse ce texte écrire du balisage dans la page. Utilisez `<%= %>` pour le texte d'utilisateur.
- Une valeur que le gabarit n'a pas vaut `nil`, et `<%= %>` écrit une chaîne vide pour elle. Vérifiez les données avant d'afficher.

## Voir aussi

- [Traduire un programme](translate.md) : du texte traduit dans les gabarits.
- [Servir du HTTP](server.md) : envoyer la page affichée comme réponse d'une route.
