---
title: HTTP
order: 80
---

# HTTP

Os módulos web têm um módulo para cada lado do HTTP. O servidor responde às requisições, e o cliente as envia. Os dois falam HTTP/1.1 e HTTP/2, e o servidor também fala WebSocket e eventos enviados pelo servidor.

| Módulo | Para que serve |
|---|---|
| [`@std.http`] | Códigos de status HTTP, erros e cabeçalhos. |
| [`@std.http.server`] | Um servidor web: rotas, requisições e respostas, HTTP/1.1 e HTTP/2, WebSocket e eventos enviados pelo servidor. |
| [`@std.http.client`] | Um cliente HTTP com um pool de conexões, HTTP/2, novas tentativas e proxies. |
| [`@std.http.middleware`] | Middlewares prontos: log, CORS, sessões, limites de taxa, compressão e arquivos estáticos. |
| [`@std.http.jar`] | Um pote de cookies que segue a Public Suffix List. |
| [`@std.http.acme`] | Certificados de uma autoridade ACME, como a Let's Encrypt. |

Um manipulador de rota retorna a sua resposta. O middleware de [`@std.http.middleware`] roda antes e depois de cada manipulador.

## Veja também

- [Sirva HTTP](../guides/server.md): uma aplicação web na prática.
- [Chame uma API HTTP](../guides/client.md): o cliente na prática.
