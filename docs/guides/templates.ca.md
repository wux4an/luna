---
title: Renderitza text i HTML
order: 240
---

# Renderitza text i HTML

[`@std.template`] omple un text amb dades. Una plantilla és una cadena amb etiquetes `<% %>` que contenen codi Lua. La seva etiqueta de sortida, `<%= %>`, escapa el valor per a HTML, així que el text d'un usuari no pot afegir una etiqueta a la pàgina. [`@std.html`] analitza i escapa HTML per als casos que una plantilla no cobreix.

## Omple una plantilla amb dades

[`template.render`] compila una plantilla i la omple amb una taula de dades. Una etiqueta `<%= %>` escriu el valor de la seva expressió:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Escapa valors per a HTML

`<%= %>` escapa els caràcters `&`, `<`, `>`, `"` i `'`. Un valor que conté marques s'escriu com a text, no com a etiqueta:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Fes servir `<%- %>` només per a un valor que has comprovat tu mateix. Escriu el valor sense escapar-lo.

## Repeteix una part d'una plantilla

El codi dins de `<% %>` s'executa a la plantilla. Un bucle repeteix el text entre les seves etiquetes:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compila una plantilla una sola vegada

Un programa que renderitza la mateixa plantilla moltes vegades la compila una sola vegada. [`template.compile`] retorna una funció que rep les dades i retorna el text:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Llegeix una plantilla d'un fitxer

[`template.compile_file`] llegeix una plantilla amb [`@std.fs`]. Una plantilla pot nomenar una altra amb `include`, i els noms són relatius al fitxer. Guarda les plantilles en un directori, i incrusta-les amb [`@std.embed`] quan el programa es distribueix com a binari.

## Analitza HTML

[`html.parse`] llegeix un document HTML, i mai no falla: corregeix les etiquetes que no es tanquen en l'ordre correcte, com ho fa un navegador. [`html.escape`] escapa text per a una pàgina HTML, i [`html.unescape`] torna a convertir les entitats d'HTML en caràcters:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## Què pot sortir malament

- Una plantilla amb una etiqueta que no es tanca dona `nil`, un missatge i un codi. Llegeix el missatge: nomena la línia de la plantilla.
- Una etiqueta `<%- %>` amb text d'usuari permet que aquell text escrigui marques a la pàgina. Fes servir `<%= %>` per al text d'usuari.
- Un valor que la plantilla no té és `nil`, i `<%= %>` escriu una cadena buida per a ell. Comprova les dades abans de renderitzar.

## Vegeu també

- [Tradueix un programa](translate.md): text traduït dins de plantilles.
- [Serveix HTTP](server.md): enviar la pàgina renderitzada com a resposta d'una ruta.
