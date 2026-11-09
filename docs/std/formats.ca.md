---
title: Formats de dades
order: 20
---

# Formats de dades

Aquests mòduls llegeixen i escriuen els formats que els programes intercanvien i guarden. Cadascun llegeix un text en valors de Lua, i escriu els valors de Lua de nou en text.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.json`] | JSON, amb JSON Lines i enters exactes. |
| [`@std.toml`] | Documents TOML, com els que s'usen en fitxers de configuració. |
| [`@std.yaml`] | Documents YAML, amb el nucli del esquema YAML 1.2. |
| [`@std.xml`] | Documents XML: analitzar-los, escriure'ls i buscar-hi elements. |
| [`@std.ini`] | Fitxers INI, amb les seves seccions i claus. |
| [`@std.csv`] | Files i registres CSV, amb una fila de capçalera. |
| [`@std.dotenv`] | Fitxers `.env` de línies `NAME=value`. |
| [`@std.serialize`] | Valors de Lua com a codi Lua, i a l'inrevés, en un ordre determinista. |
| [`@std.schema`] | Comprovar que un valor té la forma que dona una descripció. |
| [`@std.markdown`] | Markdown com a arbre de sintaxi o com a HTML, amb metadades inicials. |
| [`@std.html`] | Analitzar HTML com ho fa un navegador, i escapar el text per a una pàgina HTML. |

Descodificar un text que no és vàlid retorna `nil`, un missatge i un codi. Codificar un valor que el format no pot contenir llança un error. Per exemple, [`json.encode`] rebutja `math.huge`, perquè JSON no té infinit.

## Vegeu també

- [Llegir fitxers de configuració](../guides/settings.md): llegir fitxers TOML, YAML, JSON i `.env`.
- [Analitzar text](../guides/parsing.md): llegir CSV i Markdown.
