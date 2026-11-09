---
title: HTTP
order: 80
---

# HTTP

Els mòduls web tenen un mòdul per a cada costat de HTTP. El servidor respon les peticions, i el client les envia. Tots dos parlen HTTP/1.1 i HTTP/2, i el servidor també parla WebSocket i esdeveniments enviats pel servidor.

| Mòdul | Per a què serveix |
|---|---|
| [`@std.http`] | Codis d'estat HTTP, errors i capçaleres. |
| [`@std.http.server`] | Un servidor web: rutes, peticions i respostes, HTTP/1.1 i HTTP/2, WebSocket i esdeveniments enviats pel servidor. |
| [`@std.http.client`] | Un client HTTP amb un grup de connexions, HTTP/2, reintents i proxies. |
| [`@std.http.middleware`] | Middleware preparat: registres, CORS, sessions, límits de freqüència, compressió i fitxers estàtics. |
| [`@std.http.jar`] | Un calaix de galetes que segueix la Public Suffix List. |
| [`@std.http.acme`] | Certificats d'una autoritat ACME, com Let's Encrypt. |

Un gestor de rutes retorna la seva resposta. El middleware de [`@std.http.middleware`] s'executa abans i després de cada gestor.

## Vegeu també

- [Servir HTTP](../guides/server.md): una aplicació web a la pràctica.
- [Cridar una API HTTP](../guides/client.md): el client a la pràctica.
