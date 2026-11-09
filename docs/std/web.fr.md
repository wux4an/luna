---
title: HTTP
order: 80
---

# HTTP

Les modules web ont un module pour chaque côté de HTTP. Le serveur répond aux requêtes, et le client les envoie. Les deux parlent HTTP/1.1 et HTTP/2, et le serveur parle aussi WebSocket et les événements envoyés par le serveur.

| Module | À quoi il sert |
|---|---|
| [`@std.http`] | Codes de statut HTTP, erreurs et en-têtes. |
| [`@std.http.server`] | Un serveur web : routes, requêtes et réponses, HTTP/1.1 et HTTP/2, WebSocket et événements envoyés par le serveur. |
| [`@std.http.client`] | Un client HTTP avec un pool de connexions, HTTP/2, nouvelles tentatives et proxys. |
| [`@std.http.middleware`] | Middlewares prêts à l'emploi : journaux, CORS, sessions, limites de débit, compression et fichiers statiques. |
| [`@std.http.jar`] | Un pot à cookies qui suit la Public Suffix List. |
| [`@std.http.acme`] | Certificats d'une autorité ACME comme Let's Encrypt. |

Un gestionnaire de route renvoie sa réponse. Les middlewares de [`@std.http.middleware`] s'exécutent avant et après chaque gestionnaire.

## Voir aussi

- [Servir du HTTP](../guides/server.md) : une application web en pratique.
- [Appeler une API HTTP](../guides/client.md) : le client en pratique.
