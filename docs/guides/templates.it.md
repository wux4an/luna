---
title: Generare testo e HTML
order: 240
---

# Generare testo e HTML

[`@std.template`] riempie un testo con dei dati. Un template è una stringa con tag `<% %>` che contengono codice Lua. Il suo tag di output, `<%= %>`, esegue l'escape del valore per HTML, così il testo di un utente non può aggiungere un tag alla pagina. [`@std.html`] analizza ed esegue l'escape di HTML per i casi che un template non copre.

## Riempire un template con dati

[`template.render`] compila un template e lo riempie con una tabella di dati. Un tag `<%= %>` scrive il valore della sua espressione:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Fare l'escape dei valori per HTML

`<%= %>` esegue l'escape dei caratteri `&`, `<`, `>`, `"` e `'`. Un valore che contiene markup viene scritto come testo, non come tag:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Usa `<%- %>` solo per un valore che hai verificato tu. Scrive il valore senza fare l'escape.

## Ripetere una parte di un template

Il codice in `<% %>` gira nel template. Un ciclo ripete il testo tra i suoi tag:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compilare un template una volta sola

Un programma che esegue il rendering dello stesso template molte volte lo compila una sola volta. [`template.compile`] restituisce una funzione che riceve i dati e restituisce il testo:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Leggere un template da un file

[`template.compile_file`] legge un template con [`@std.fs`]. Un template può nominare un altro template con `include`, e i nomi sono relativi al file. Conserva i template in una directory, e incorporali con [`@std.embed`] quando il programma viene distribuito come binario.

## Analizzare HTML

[`html.parse`] legge un documento HTML, e non fallisce mai: sistema i tag non chiusi nell'ordine giusto, come fa un browser. [`html.escape`] esegue l'escape di un testo per una pagina HTML, e [`html.unescape`] riporta le entità di HTML ai caratteri:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## Cosa può andare storto

- Un template con un tag non chiuso dà `nil`, un messaggio e un codice. Leggi il messaggio: indica la riga del template.
- Un tag `<%- %>` con testo di un utente permette a quel testo di scrivere markup nella pagina. Usa `<%= %>` per il testo di un utente.
- Un valore che il template non ha è `nil`, e `<%= %>` scrive una stringa vuota per lui. Controlla i dati prima del rendering.

## Vedi anche

- [Tradurre un programma](translate.md): testo tradotto nei template.
- [Servire HTTP](server.md): inviare la pagina generata come risposta di una route.
