---
title: Text și octeți
order: 30
---

# Text și octeți

Aceste module lucrează cu caracterele și octeții unui șir. Un text este un șir UTF-8, iar octeții sunt date binare într-un șir. Lua 5.1 numără octeți, deci modulele de aici numără caractere acolo unde contează.

| Modul | Pentru ce este |
|---|---|
| [`@std.text`] | Taie, împarte, completează, înfășoară și schimbă caja textului. |
| [`@std.fmt`] | Formatează numere, dimensiuni, tabele și forme de plural pentru oameni. |
| [`@std.utf8`] | Text UTF-8: caractere, lungimi, caja, normalizare și lățime. |
| [`@std.encoding`] | Base64, base32, base58, hex, procente și alte codificări ale octeților. |
| [`@std.bytes`] | Date binare: construiește, citește, împarte și împachetează octeți. |
| [`@std.bit`] | Operații pe biți cu numere întregi. |
| [`@std.int64`] | Numere întregi pe 64 de biți, pe care un număr Lua nu le poate ține exact. |
| [`@std.pattern`] | Glob-uri de nume de fișiere, precum `*.lua` și `**`. |
| [`@std.regex`] | Expresii regulate cu PCRE2 și JIT-ul lui. |
| [`@std.peg`] | Parsere construite din reguli, cu LPeg. |
| [`@std.shlex`] | Împarte și unește linii de comandă așa cum le citește un shell. |
| [`@std.template`] | Șabloane de text și HTML, cu ieșire scăpată. |
| [`@std.url`] | URL-uri așa cum le analizează standardul WHATWG, cu șiruri de interogare. |
| [`@std.mime`] | Tipul MIME al unui nume de fișier și extensiile unui tip. |
| [`@std.semver`] | Versiuni semantice: analizează, compară și potrivește intervale. |

## Vezi și

- [Analizează text](../guides/parsing.md): alegerea între uneltele care se potrivesc.
- [Generează text și HTML](../guides/templates.md): șabloanele în practică.
