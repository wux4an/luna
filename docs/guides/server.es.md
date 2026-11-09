---
title: Servir HTTP
order: 150
---

# Servir HTTP

[`@std.http.server`] construye una aplicación web: rutas que coinciden con un método y una ruta de URL, los manejadores que las responden, y middleware que se ejecuta antes o después de cada petición. Esta guía construye una aplicación pequeña, la prueba sin red, y después la sirve.

## Añadir una ruta

Crea la aplicación con `server.app()`. Cada ruta es un método, como `app:get`, una ruta y un manejador. Un segmento de ruta que empieza con `:` es un parámetro, y el manejador lo lee con `c:param`:

```lua
local server = require("@std.http.server")
local app = server.app()

app:get("/hello/:name", function(c)
  return c:text("Hello, " .. c:param("name") .. "!")
end)

local res = app:test({ method = "GET", path = "/hello/Ada" })
res.status --> 200
res:text() --> "Hello, Ada!"
```

El manejador devuelve la respuesta. `c:text` responde con texto, `c:html` con HTML y `c:json` con JSON.

## Leer JSON de una petición

`c:json_body` decodifica el cuerpo de una petición como JSON. Define el estado de la respuesta con `c:status` antes de responder:

```lua
local server = require("@std.http.server")
local app = server.app()

app:post("/users", function(c)
  local user = c:json_body()
  return c:status(201):json({ id = 1, name = user.name })
end)

local res = app:test({ method = "POST", path = "/users", json = { name = "Ana" } })
res.status --> 201
res:json().name --> "Ana"
```

## Leer un cuerpo grande a medida que llega

`c:body` lee el cuerpo completo antes de devolver el control, lo que sirve para un formulario o un documento JSON. Una subida que quieres revisar, contar o escribir en disco por partes necesita `stream_request_body = true` en las opciones de la aplicación. Entonces `c:body_reader` te da `read(n)`, que devuelve hasta `n` bytes según llegan, y `nil` al final:

```lua
local http = require("@std.http")
local server = require("@std.http.server")
local app = server.app({ stream_request_body = true })

app:post("/upload", function(c)
  local body = c:body_reader()
  -- The first bytes decide. A refused upload is not read any further.
  if body:read(4) ~= "PK\3\4" then return http.error.unsupported_media_type("a zip file expected") end
  local size = 4
  local piece = body:read()
  while piece do
    size = size + #piece
    piece = body:read()
  end
  return c:text("received " .. size .. " bytes")
end)

app:test({ method = "POST", path = "/upload", body = "PK\3\4 and more" }):text() --> "received 13 bytes"
app:test({ method = "POST", path = "/upload", body = "plain text" }).status --> 415
```

Los límites siguen valiendo mientras el cuerpo llega. El servidor responde `413` cuando el cuerpo supera el `body_limit` de la aplicación (4 MiB por defecto; sube `limits.body_bytes` en `listen` para subidas más grandes), y `408` cuando el cliente deja de enviar. Un cuerpo se lee una sola vez: después de `c:body_reader`, `c:body`, `c:form` y `c:bind` lanzan un error.

## Elegir los métodos y la cabecera Server

Una aplicación acepta los métodos estándar (no `TRACE`) y responde `501` a cualquier otro. Pasa `methods` para aceptar menos: la lista es el conjunto completo, así que debes nombrar `HEAD` y `OPTIONS` si los quieres. La cabecera `Server` está desactivada por defecto; `server_header = true` envía el `name` de la aplicación:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Leer valores de la consulta

`c:query` lee un valor de la cadena de consulta, y `c:query_int` lo lee como número entero. Un valor por defecto se aplica cuando el valor falta:

```lua
local server = require("@std.http.server")
local app = server.app()

app:get("/items", function(c)
  local page = c:query_int("page", 1)
  return c:text("page " .. page)
end)

app:test({ method = "GET", path = "/items?page=3" }):text() --> "page 3"
app:test({ method = "GET", path = "/items" }):text() --> "page 1"
```

## Servir archivos de un directorio

`mw.static` responde a las peticiones de archivos de un directorio. Es middleware, así que lo añades con `app:use`. Su primer argumento es el directorio:

```lua
local server = require("@std.http.server")
local mw = require("@std.http.middleware")
local fs = require("@std.fs")
assert(fs.write("public/index.html", "<h1>Hi</h1>", { parents = true }))

local app = server.app()
app:use(mw.static("public"))

local res = app:test({ method = "GET", path = "/index.html" })
res.status --> 200
res:text() --> "<h1>Hi</h1>"
```

## Añadir middleware

El middleware se ejecuta antes de cada ruta y puede cambiar la petición o la respuesta. `mw.logger` escribe una línea por cada petición, y `mw.request_id` añade un identificador a cada respuesta. Este ejemplo guarda las líneas del registro en una tabla en vez de escribirlas:

```lua
local server = require("@std.http.server")
local mw = require("@std.http.middleware")

local lines = {}
local app = server.app()
app:use(mw.logger({ output = function(line) lines[#lines + 1] = line end }))
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).status --> 200
#lines --> 1
```

## Responder a los errores

Un manejador que lanza un error recibe la respuesta `500`, y el servidor sigue funcionando. El servidor escribe el método, la ruta y el error en stderr. Una ruta que no existe recibe `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Escuchar en un puerto

`app:listen` inicia el servidor y espera peticiones. No devuelve el control hasta que el programa se detiene. Usa un puerto libre en la máquina, y un host al que puedas llegar, como `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Abre `http://127.0.0.1:8080/` en un navegador, o ejecuta `curl` contra él. Detén el programa con `Ctrl-C`.

## Qué puede salir mal

- Un puerto que usa otro programa hace que `listen` falle. Elige otro puerto, o detén el programa que lo usa.
- Una aplicación no tiene un secreto propio. Un middleware que necesita una clave, como `mw.flash` o `mw.encrypt_cookie`, la recibe como opción propia.
- Un cuerpo de petición que no es JSON hace que `c:json_body` lance un error. El servidor responde `400` con un mensaje que dice que el cuerpo no es JSON. Revisa el cuerpo con [`@std.schema`] antes de usarlo.

## Ver también

- [Llamar a una API HTTP](client.md): el otro lado de las mismas peticiones.
- [Usar una base de datos](database.md): guardar lo que responden los manejadores.
