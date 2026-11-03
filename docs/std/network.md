---
title: Networking
order: 70
---

# Networking

These modules open connections, secure them, compress what they send and read archives.

| Module | What it is for |
|---|---|
| [`@std.net`] | TCP and Unix sockets, UDP, multicast, DNS and IP addresses. |
| [`@std.tls`] | TLS connections and servers, with certificates. |
| [`@std.url`] | URLs as the WHATWG standard parses them, and query strings. |
| [`@std.compress`] | gzip, zlib, deflate, brotli and zstd compression. |
| [`@std.archive`] | Read, write and extract `tar` and `zip` archives. |

Sockets wait through [`@std.async`] when a program uses it. Without it, they block the program until they are ready.

## See also

- [Serve HTTP](../guides/server.md): the web server, which is built on these modules.
- [Call an HTTP API](../guides/client.md): the web client.
