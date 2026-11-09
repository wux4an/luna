---
title: Text i bytes
order: 30
---

# Text i bytes

Aquests mòduls treballen amb els caràcters i els bytes d'una cadena. Un text és una cadena UTF-8, i els bytes són dades binàries dins d'una cadena. Lua 5.1 compta bytes, així que els mòduls d'aquí compten caràcters quan cal.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.text`] | Retallar, partir, omplir, ajustar i canviar les majúscules del text. |
| [`@std.fmt`] | Formatar nombres, mides, taules i formes plurals per a persones. |
| [`@std.utf8`] | Text UTF-8: caràcters, longituds, majúscules, normalització i amplada. |
| [`@std.encoding`] | Base64, base32, base58, hexadecimal, percent i altres codificacions de bytes. |
| [`@std.bytes`] | Dades binàries: construir, llegir, partir i empaquetar bytes. |
| [`@std.bit`] | Operacions de bits sobre enters. |
| [`@std.int64`] | Enters de 64 bits, que un nombre de Lua no pot contenir exactament. |
| [`@std.pattern`] | Patrons de noms de fitxer com `*.lua` i `**`. |
| [`@std.regex`] | Expressions regulars amb PCRE2 i el seu JIT. |
| [`@std.peg`] | Analitzadors construïts amb regles, amb LPeg. |
| [`@std.shlex`] | Partir i unir línies de comandes com les llegeix una shell. |
| [`@std.template`] | Plantilles de text i HTML, amb sortida escapada. |
| [`@std.url`] | URL tal com els analitza l'estàndard WHATWG, amb cadenes de consulta. |
| [`@std.mime`] | El tipus MIME d'un nom de fitxer, i les extensions d'un tipus. |
| [`@std.semver`] | Versions semàntiques: analitzar, comparar i comparar rangs. |

## Vegeu també

- [Analitzar text](../guides/parsing.md): com triar entre les eines que coincideixen.
- [Generar text i HTML](../guides/templates.md): plantilles a la pràctica.
