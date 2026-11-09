---
title: Envia fitxers dins del binari
order: 100
---

# Envia fitxers dins del binari

[`@std.embed`] posa fitxers dins d'un binari. Un programa que fa `luna build` pot llegir un esquema, una plantilla o una pàgina web des de dins de si mateix, així que el binari funciona sense cap altre fitxer al costat. Aquesta guia incrusta un fitxer i un conjunt de fitxers, i els llegeix.

Els exemples següents necessiten fitxers al costat del script. Els seus blocs no s'executen en les proves, així que es mostren tal com s'escriuen.

## Incrusta un fitxer

[`embed.file`] declara un fitxer i retorna el seu contingut. Dona-li un camí literal, una cadena escrita en el codi, perquè `luna build` trobi el fitxer. Amb `schema.sql` al costat del script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Amb `luna run`, el fitxer es llegeix del disc quan s'executa la crida. En un binari, el fitxer és dins del programa, i el disc no es llegeix.

## Incrusta un conjunt de fitxers

[`embed.files`] declara cada fitxer que coincideix amb els seus patrons. Retorna un sistema de fitxers de només lectura amb les funcions `read`, `list`, `exists` i `size`. Els patrons usen les regles de [`pattern.match`]. Amb els fitxers `static/index.html` i `static/style.css` al costat del script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Compila un binari amb els fitxers

`luna build` troba les crides de `embed.file` i `embed.files` en el programa, i llegeix els fitxers en el moment de compilar. Un binari compilat així funciona en qualsevol lloc, fins i tot després que s'elimini el directori:

```sh
luna build app.lua -o app
```

Els arguments de `embed` han de ser cadenes literals. Un camí que es construeix en executar, com `embed.file(dir .. "/x.sql")`, no el troba `luna build`, i el binari falla quan s'executa la crida.

## Què pot sortir malament

- Un patró sense cap fitxer que coincideixi és un error. `luna build` l'informa, i amb `luna run` la crida llança un error.
- El lint `embed-unresolved` (`L1052`) informa d'una crida que `luna build` no pot resoldre, com un camí que no és literal. Un lint de correcció atura la compilació fins que arregles la crida.
- Un fitxer que canvia després de la compilació no és dins del binari. Compila de nou per incrustar el text canviat.

## Vegeu també

- [Fes un binari més petit](size.md): què afegeix cada fitxer al binari.
- [Llegeix, escriu i vigila fitxers](files.md): llegir fitxers en executar, des del disc.
