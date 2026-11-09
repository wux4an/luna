---
title: Réseau
order: 70
---

# Réseau

Ces modules ouvrent des connexions, les sécurisent, compressent ce qu'elles envoient et lisent des archives.

| Module | À quoi il sert |
|---|---|
| [`@std.net`] | Sockets TCP et Unix, UDP, multidiffusion, DNS et adresses IP. |
| [`@std.tls`] | Connexions et serveurs TLS, avec certificats. |
| [`@std.url`] | URL analysées comme le fait le standard WHATWG, et chaînes de requête. |
| [`@std.compress`] | Compression gzip, zlib, deflate, brotli et zstd. |
| [`@std.archive`] | Lire, écrire et extraire des archives `tar` et `zip`. |

Les sockets attendent par [`@std.async`] quand un programme l'utilise. Sans lui, elles bloquent le programme jusqu'à ce qu'elles soient prêtes.

## Voir aussi

- [Servir du HTTP](../guides/server.md) : le serveur web, construit sur ces modules.
- [Appeler une API HTTP](../guides/client.md) : le client web.
