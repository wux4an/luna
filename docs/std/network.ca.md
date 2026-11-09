---
title: Xarxes
order: 70
---

# Xarxes

Aquests mòduls obren connexions, les protegeixen, comprimeixen el que envien i llegeixen arxius.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.net`] | Sockets TCP i Unix, UDP, multidifusió, DNS i adreces IP. |
| [`@std.tls`] | Connexions i servidors TLS, amb certificats. |
| [`@std.url`] | URL tal com els analitza l'estàndard WHATWG, i cadenes de consulta. |
| [`@std.compress`] | Compressió gzip, zlib, deflate, brotli i zstd. |
| [`@std.archive`] | Llegir, escriure i extreure arxius `tar` i `zip`. |

Els sockets esperen a través de [`@std.async`] quan un programa l'usa. Sense ell, bloquegen el programa fins que estan a punt.

## Vegeu també

- [Servir HTTP](../guides/server.md): el servidor web, que es construeix sobre aquests mòduls.
- [Cridar una API HTTP](../guides/client.md): el client web.
