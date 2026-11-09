---
title: HTTP
order: 80
---

# HTTP

Los módulos web tienen un módulo para cada lado de HTTP. El servidor responde a las peticiones, y el cliente las envía. Ambos hablan HTTP/1.1 y HTTP/2, y el servidor también habla WebSocket y eventos enviados por el servidor.

| Módulo | Para qué sirve |
|---|---|
| [`@std.http`] | Códigos de estado, errores y encabezados de HTTP. |
| [`@std.http.server`] | Un servidor web: rutas, peticiones y respuestas, HTTP/1.1 y HTTP/2, WebSocket y eventos enviados por el servidor. |
| [`@std.http.client`] | Un cliente HTTP con un pool de conexiones, HTTP/2, reintentos y proxies. |
| [`@std.http.middleware`] | Middleware listo para usar: registros, CORS, sesiones, límites de tasa, compresión y archivos estáticos. |
| [`@std.http.jar`] | Un almacén de cookies que sigue la Public Suffix List. |
| [`@std.http.acme`] | Certificados de una autoridad ACME, como Let's Encrypt. |

Un manejador de ruta devuelve su respuesta. El middleware de [`@std.http.middleware`] se ejecuta antes y después de cada manejador.

## Ver también

- [Sirve HTTP](../guides/server.md): una aplicación web en la práctica.
- [Llama a una API HTTP](../guides/client.md): el cliente en la práctica.
