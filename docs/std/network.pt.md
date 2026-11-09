---
title: Rede
order: 70
---

# Rede

Estes módulos abrem conexões, as protegem, comprimem o que enviam e leem arquivos.

| Módulo | Para que serve |
|---|---|
| [`@std.net`] | Sockets TCP e Unix, UDP, multicast, DNS e endereços IP. |
| [`@std.tls`] | Conexões e servidores TLS, com certificados. |
| [`@std.url`] | URLs como o padrão WHATWG as analisa, e strings de consulta. |
| [`@std.compress`] | Compressão gzip, zlib, deflate, brotli e zstd. |
| [`@std.archive`] | Lê, escreve e extrai arquivos `tar` e `zip`. |

Os sockets esperam pelo [`@std.async`] quando um programa o usa. Sem ele, bloqueiam o programa até ficarem prontos.

## Veja também

- [Sirva HTTP](../guides/server.md): o servidor web, construído sobre estes módulos.
- [Chame uma API HTTP](../guides/client.md): o cliente web.
