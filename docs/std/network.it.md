---
title: Rete
order: 70
---

# Rete

Questi moduli aprono connessioni, le proteggono, comprimono ciò che inviano e leggono archivi.

| Modulo | A cosa serve |
|---|---|
| [`@std.net`] | Socket TCP e Unix, UDP, multicast, DNS e indirizzi IP. |
| [`@std.tls`] | Connessioni e server TLS, con certificati. |
| [`@std.url`] | URL analizzati come li analizza lo standard WHATWG, e stringhe di query. |
| [`@std.compress`] | Compressione gzip, zlib, deflate, brotli e zstd. |
| [`@std.archive`] | Legge, scrive ed estrae archivi `tar` e `zip`. |

I socket attendono tramite [`@std.async`] quando un programma lo usa. Altrimenti bloccano il programma finché non sono pronti.

## Vedi anche

- [Servi HTTP](../guides/server.md): il server web, costruito su questi moduli.
- [Chiama un'API HTTP](../guides/client.md): il client web.
