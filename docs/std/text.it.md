---
title: Testo e byte
order: 30
---

# Testo e byte

Questi moduli lavorano con i caratteri e i byte di una stringa. Un testo è una stringa UTF-8, e i byte sono dati binari in una stringa. Lua 5.1 conta i byte, quindi questi moduli contano i caratteri dove serve.

| Modulo | A cosa serve |
|---|---|
| [`@std.text`] | Taglia, divide, riempie, va a capo e cambia le maiuscole del testo. |
| [`@std.fmt`] | Formatta numeri, dimensioni, tabelle e forme plurali per le persone. |
| [`@std.utf8`] | Testo UTF-8: caratteri, lunghezze, maiuscole, normalizzazione e larghezza. |
| [`@std.encoding`] | Base64, base32, base58, esadecimale, percent e altre codifiche di byte. |
| [`@std.bytes`] | Dati binari: costruire, leggere, dividere e impacchettare byte. |
| [`@std.bit`] | Operazioni sui bit degli interi. |
| [`@std.int64`] | Interi a 64 bit, che un numero Lua non può contenere esattamente. |
| [`@std.pattern`] | Glob sui nomi di file come `*.lua` e `**`. |
| [`@std.regex`] | Espressioni regolari con PCRE2 e il suo JIT. |
| [`@std.peg`] | Parser costruiti da regole, con LPeg. |
| [`@std.shlex`] | Divide e unisce le righe di comando come le legge una shell. |
| [`@std.template`] | Template di testo e HTML, con output con escape. |
| [`@std.url`] | URL analizzati come li analizza lo standard WHATWG, con stringhe di query. |
| [`@std.mime`] | Il tipo MIME di un nome di file, e le estensioni di un tipo. |
| [`@std.semver`] | Versioni semantiche: analizzarle, confrontarle e trovare intervalli. |

## Vedi anche

- [Analizza il testo](../guides/parsing.md): come scegliere tra gli strumenti di confronto.
- [Genera testo e HTML](../guides/templates.md): i template in pratica.
