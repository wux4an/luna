---
title: Randează text și HTML
order: 240
---

# Randează text și HTML

[`@std.template`] completează un text cu date. Un șablon este un șir cu etichete `<% %>` care conțin cod Lua. Eticheta de ieșire, `<%= %>`, escapează valoarea pentru HTML, deci textul unui utilizator nu poate adăuga o etichetă în pagină. [`@std.html`] analizează și escapează HTML pentru cazurile pe care șablonul nu le acoperă.

## Completează un șablon cu date

[`template.render`] compilează un șablon și îl completează cu un tabel de date. O etichetă `<%= %>` scrie valoarea expresiei sale:

```lua
local template = require("@std.template")

template.render("<li><%= item %></li>", { item = "Tea" }) --> "<li>Tea</li>"
```

## Escapează valorile pentru HTML

`<%= %>` escapează caracterele `&`, `<`, `>`, `"` și `'`. O valoare care conține markup este scrisă ca text, nu ca etichetă:

```lua
local template = require("@std.template")

template.render("<p><%= text %></p>", { text = "<b>bold</b>" }) --> "<p>&lt;b&gt;bold&lt;/b&gt;</p>"
```

Folosește `<%- %>` doar pentru o valoare pe care ai verificat-o tu. Scrie valoarea fără escapare.

## Repetă o parte dintr-un șablon

Codul din `<% %>` rulează în șablon. O buclă repetă textul dintre etichetele sale:

```lua
local template = require("@std.template")

local page = template.render(
  "<ul><% for _, name in ipairs(names) do %><li><%= name %></li><% end %></ul>",
  { names = { "Ana", "Bo" } }
)
page --> "<ul><li>Ana</li><li>Bo</li></ul>"
```

## Compilează un șablon o singură dată

Un program care randează același șablon de multe ori îl compilează o singură dată. [`template.compile`] returnează o funcție care primește datele și returnează textul:

```lua
local template = require("@std.template")

local item = template.compile("<li><%= item %></li>")
item({ item = "Tea" }) --> "<li>Tea</li>"
item({ item = "Milk" }) --> "<li>Milk</li>"
```

## Citește un șablon dintr-un fișier

[`template.compile_file`] citește un șablon cu [`@std.fs`]. Un șablon poate numi alt șablon cu `include`, iar numele sunt relative la fișier. Păstrează șabloanele într-un director și include-le cu [`@std.embed`] când programul se livrează ca binar.

## Analizează HTML

[`html.parse`] citește un document HTML și nu eșuează niciodată: repară etichetele care nu sunt închise în ordinea corectă, așa cum face un browser. [`html.escape`] escapează un text pentru o pagină HTML, iar [`html.unescape`] transformă entitățile HTML înapoi în caractere:

```lua
local html = require("@std.html")

html.escape("Tom & Jerry <3") --> "Tom &amp; Jerry &lt;3"
html.unescape("Tom &amp; Jerry") --> "Tom & Jerry"
```

## Ce poate merge greșit

- Un șablon cu o etichetă care nu este închisă dă `nil`, un mesaj și un cod. Citește mesajul: el numește linia din șablon.
- O etichetă `<%- %>` cu text de la utilizator lasă textul respectiv să scrie markup în pagină. Folosește `<%= %>` pentru textul utilizatorului.
- O valoare pe care șablonul nu o are este `nil`, iar `<%= %>` scrie un șir gol pentru ea. Verifică datele înainte să randezi.

## Vezi și

- [Traduce un program](translate.md): text tradus în șabloane.
- [Servește HTTP](server.md): trimiterea paginii randate ca răspuns al unei rute.
