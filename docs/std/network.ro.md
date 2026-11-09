---
title: Rețea
order: 70
---

# Rețea

Aceste module deschid conexiuni, le securizează, comprimă ce trimit și citesc arhive.

| Modul | Pentru ce este |
|---|---|
| [`@std.net`] | Socket-uri TCP și Unix, UDP, multicast, DNS și adrese IP. |
| [`@std.tls`] | Conexiuni și servere TLS, cu certificate. |
| [`@std.url`] | URL-uri așa cum le analizează standardul WHATWG, și șiruri de interogare. |
| [`@std.compress`] | Compresie gzip, zlib, deflate, brotli și zstd. |
| [`@std.archive`] | Citește, scrie și extrage arhive `tar` și `zip`. |

Socket-urile așteaptă prin [`@std.async`] când un program îl folosește. Fără el, blochează programul până când sunt gata.

## Vezi și

- [Servește HTTP](../guides/server.md): serverul web, construit pe aceste module.
- [Apelează un API HTTP](../guides/client.md): clientul web.
