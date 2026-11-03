---
title: HTTP
order: 80
---

# HTTP

The web modules have one module for each side of HTTP. The server answers requests, and the client sends them. Both speak HTTP/1.1 and HTTP/2, and the server also speaks WebSocket and server-sent events.

| Module | What it is for |
|---|---|
| [`@std.http`] | HTTP status codes, errors and headers. |
| [`@std.http.server`] | A web server: routes, requests and answers, HTTP/1.1 and HTTP/2, WebSocket and server-sent events. |
| [`@std.http.client`] | An HTTP client with a pool of connections, HTTP/2, retries and proxies. |
| [`@std.http.middleware`] | Ready-made middleware: logging, CORS, sessions, rate limits, compression and static files. |
| [`@std.http.jar`] | A cookie jar that follows the Public Suffix List. |
| [`@std.http.acme`] | Certificates from an ACME authority such as Let's Encrypt. |

A route handler returns its answer. The middleware of [`@std.http.middleware`] runs before and after each handler.

## See also

- [Serve HTTP](../guides/server.md): a web application in practice.
- [Call an HTTP API](../guides/client.md): the client in practice.
