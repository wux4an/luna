---
title: HTTP
order: 80
---

# HTTP

Modulele web au câte un modul pentru fiecare parte a HTTP. Serverul răspunde la cereri, iar clientul le trimite. Ambele vorbesc HTTP/1.1 și HTTP/2, iar serverul vorbește și WebSocket și server-sent events.

| Modul | Pentru ce este |
|---|---|
| [`@std.http`] | Coduri de stare HTTP, erori și antete. |
| [`@std.http.server`] | Un server web: rute, cereri și răspunsuri, HTTP/1.1 și HTTP/2, WebSocket și server-sent events. |
| [`@std.http.client`] | Un client HTTP cu un pool de conexiuni, HTTP/2, reîncercări și proxy-uri. |
| [`@std.http.middleware`] | Middleware gata făcut: jurnalizare, CORS, sesiuni, limite de rată, compresie și fișiere statice. |
| [`@std.http.jar`] | Un cookie jar care urmează Public Suffix List. |
| [`@std.http.acme`] | Certificate de la o autoritate ACME, precum Let's Encrypt. |

Un handler de rută întoarce răspunsul lui. Middleware-ul din [`@std.http.middleware`] rulează înainte și după fiecare handler.

## Vezi și

- [Servește HTTP](../guides/server.md): o aplicație web în practică.
- [Apelează un API HTTP](../guides/client.md): clientul în practică.
