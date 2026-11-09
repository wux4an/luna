---
title: HTTP
order: 80
---

# HTTP

I moduli web hanno un modulo per ciascun lato di HTTP. Il server risponde alle richieste, e il client le invia. Entrambi parlano HTTP/1.1 e HTTP/2, e il server parla anche WebSocket e server-sent events.

| Modulo | A cosa serve |
|---|---|
| [`@std.http`] | Codici di stato HTTP, errori e intestazioni. |
| [`@std.http.server`] | Un server web: route, richieste e risposte, HTTP/1.1 e HTTP/2, WebSocket e server-sent events. |
| [`@std.http.client`] | Un client HTTP con un pool di connessioni, HTTP/2, nuovi tentativi e proxy. |
| [`@std.http.middleware`] | Middleware pronti: log, CORS, sessioni, limiti di frequenza, compressione e file statici. |
| [`@std.http.jar`] | Un cookie jar che segue la Public Suffix List. |
| [`@std.http.acme`] | Certificati da un'autorità ACME come Let's Encrypt. |

Un gestore di route restituisce la sua risposta. Il middleware di [`@std.http.middleware`] gira prima e dopo ogni gestore.

## Vedi anche

- [Servi HTTP](../guides/server.md): un'applicazione web in pratica.
- [Chiama un'API HTTP](../guides/client.md): il client in pratica.
