---
title: Analitza text
order: 200
---

# Analitza text

Luna té quatre eines per trobar text, i cada una s'adapta a una feina diferent. Les funcions de cadena de Lua troben patrons simples. [`@std.pattern`] troba globs de noms de fitxer. [`@std.regex`] executa expressions regulars amb PCRE2. [`@std.peg`] construeix analitzadors a partir de regles. Per a dades en un format conegut, [`@std.csv`] i [`@std.markdown`] analitzen documents sencers. Aquesta guia mostra cada una amb un exemple curt.

## Troba patrons simples amb funcions de cadena

`string.match` i `string.gsub` de Lua llegeixen un patró simple. Un patró de Lua no és una expressió regular: no té alternatives, i `%` escapa els seus caràcters màgics:

```lua
local key, value = ("timeout=30"):match("(%w+)=(%w+)")
key --> "timeout"
value --> "30"
```

Fes servir les funcions de Lua per a formes curtes i fixes, com una clau i un valor. Fes servir [`@std.regex`] per a alternatives, parts opcionals i classes Unicode.

## Troba noms de fitxer amb globs

[`pattern.match`] indica si un camí coincideix amb un glob. `*` coincideix amb qualsevol caràcter d'un nom, `**` coincideix amb qualsevol nombre de directoris, i `{a,b}` coincideix amb una de les dues alternatives:

```lua
local pattern = require("@std.pattern")

pattern.match("src/**/*.lua", "src/lib/json.lua") --> true
pattern.match("*.{md,txt}", "notes.txt") --> true
pattern.match("*.lua", "docs/index.md") --> false
```

[`pattern.filter`] conserva els noms d'una llista que coincideixen. Les mateixes regles de glob s'apliquen a [`fs.glob`] i a [`@std.embed`].

## Troba text amb una expressió regular

[`regex.test`] indica si un patró coincideix. [`regex.match`] retorna la primera coincidència. L'índex `0` conté la coincidència completa, els grups són a `1` i següents, i un grup amb nom també és sota el seu nom:

```lua
local regex = require("@std.regex")

regex.test("\\d+", "order 66") --> true

local m = regex.match("(?<id>\\d+)-(\\d+)", "pages 10-12")
m[0] --> "10-12"
m.id --> "10"
m[2] --> "12"
```

[`regex.compile`] analitza un patró una sola vegada i retorna un objecte amb els mateixos mètodes. Guarda l'objecte quan un programa fa servir el patró moltes vegades. [`regex.gsub`] substitueix coincidències, i la substitució pot ser una funció que rep cada coincidència:

```lua
local regex = require("@std.regex")

local digits = regex.compile("\\d+")
local result, count = digits:gsub("a1 b22 c333", function(m)
  return tostring(#m[0])
end)
result --> "a1 b2 c3"
count --> 3
```

## Construeix un analitzador a partir de regles

[`@std.peg`] és LPeg, una biblioteca d'expressions d'anàlisi. Una regla és un valor, i les regles es combinen amb `*` (en seqüència), `+` (com a elecció) i `^` (com a repetició). `peg.C` captura el text que coincideix amb una regla:

```lua
local peg = require("@std.peg")

local digits = peg.R("09") ^ 1
local pair = peg.C(digits) * "=" * peg.C(digits)

local key, value = pair:match("12=34")
key --> "12"
value --> "34"
```

## Llegeix CSV

[`csv.decode`] retorna les files d'un text CSV com a llistes. Amb `header = true`, la primera fila dona nom als camps, i cada fila és una taula amb aquests noms:

```lua
local csv = require("@std.csv")

local rows = assert(csv.decode("name,city\nAna,Madrid\nBo,\"Porto, PT\"\n", { header = true }))
rows[1].name --> "Ana"
rows[2].city --> "Porto, PT"
```

[`csv.encode`] fa el contrari. Posa entre cometes un camp que conté una coma, una cometa o un salt de línia.

## Llegeix Markdown

[`markdown.to_html`] converteix Markdown a HTML. [`markdown.parse`] retorna un arbre de sintaxi, que pots modificar abans de renderitzar-lo:

```lua
local markdown = require("@std.markdown")

markdown.to_html("# Title\n\nSome *text*.\n") --> "<h1>Title</h1>\n<p>Some <em>text</em>.</p>\n"
```

## Què pot sortir malament

- Un patró de Lua que esperaves que funcionés com una expressió regular coincideix menys del que vols. Canvia a [`@std.regex`].
- [`regex.match`] genera un error per a un patró no vàlid quan crides la funció del mòdul. Compila el patró amb [`regex.compile`] per comprovar-lo primer, i llegeix el missatge.
- Un camp entre cometes que no es tanca dona `nil`, un missatge i el codi `invalid`. Una cometa dins d'un camp entre cometes s'escriu dues vegades, com a `"say ""hi"""`.

## Vegeu també

- [Llegeix fitxers de configuració](settings.md): els formats estructurats que llegeix luna.
- [Renderitza text i HTML](templates.md): l'altra direcció, de les dades al text.
