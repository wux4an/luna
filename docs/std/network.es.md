---
title: Redes
order: 70
---

# Redes

Estos módulos abren conexiones, las protegen, comprimen lo que envían y leen archivos.

| Módulo | Para qué sirve |
|---|---|
| [`@std.net`] | Sockets TCP y Unix, UDP, multidifusión, DNS y direcciones IP. |
| [`@std.tls`] | Conexiones y servidores TLS, con certificados. |
| [`@std.url`] | URL como las analiza el estándar WHATWG, y cadenas de consulta. |
| [`@std.compress`] | Compresión gzip, zlib, deflate, brotli y zstd. |
| [`@std.archive`] | Lee, escribe y extrae archivos `tar` y `zip`. |

Los sockets esperan a través de [`@std.async`] cuando un programa lo usa. Sin él, bloquean el programa hasta que están listos.

## Ver también

- [Sirve HTTP](../guides/server.md): el servidor web, que se construye sobre estos módulos.
- [Llama a una API HTTP](../guides/client.md): el cliente web.
