---
title: Serveix HTTP
order: 150
---

# Serveix HTTP

[`@std.http.server`] construeix una aplicació web: rutes que coincideixen amb un mètode i un camí, els gestors que les responen, i middleware que s'executa abans o després de cada petició. Aquesta guia construeix una petita aplicació, la prova sense xarxa, i després la serveix.

## Afegeix una ruta

Crea l'aplicació amb `server.app()`. Cada ruta és un mètode, com `app:get`, un camí i un gestor. Un segment de camí que comença amb `:` és un paràmetre, i el gestor el llegeix amb `c:param`:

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

El gestor retorna la resposta. `c:text` respon amb text, `c:html` amb HTML i `c:json` amb JSON.

## Llegeix JSON d'una petició

`c:json_body` decodifica el cos d'una petició com a JSON. Defineix l'estat de la resposta amb `c:status` abans de respondre:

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

## Llegeix un cos gran mentre arriba

`c:body` llegeix el cos sencer abans de retornar, cosa que és correcta per a un formulari o un document JSON. Una pujada que vols comprovar, comptar o escriure al disc a trossos necessita `stream_request_body = true` a les opcions de l'aplicació. Aleshores `c:body_reader` et dona `read(n)`, que retorna fins a `n` bytes a mesura que arriben, i `nil` al final:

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

Els límits continuen vigents mentre el cos es transmet. El servidor respon `413` quan el cos supera el `body_limit` de l'aplicació (4 MiB per defecte; augmenta `limits.body_bytes` a `listen` per a pujades més grans), i `408` quan el client deixa d'enviar. Un cos es llegeix una sola vegada: després de `c:body_reader`, `c:body`, `c:form` i `c:bind`, generen un error.

## Tria els mètodes i la capçalera Server

Una aplicació accepta els mètodes estàndard (no `TRACE`) i respon `501` a qualsevol altre. Passa `methods` per acceptar-ne menys: la llista és el conjunt complet, així que hi ha de nomenar `HEAD` i `OPTIONS` si els vols. La capçalera `Server` està desactivada per defecte; `server_header = true` envia el `name` de l'aplicació:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Llegeix valors de la consulta

`c:query` llegeix un valor de la cadena de consulta, i `c:query_int` el llegeix com a nombre enter. S'aplica un valor per defecte quan el valor falta:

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

## Serveix fitxers d'un directori

`mw.static` respon les peticions de fitxers d'un directori. És middleware, així que l'afegeixes amb `app:use`. El seu primer argument és el directori:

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

## Afegeix middleware

El middleware s'executa abans de cada ruta i pot canviar la petició o la resposta. `mw.logger` escriu una línia per a cada petició, i `mw.request_id` afegeix un identificador a cada resposta. Aquest exemple guarda les línies del registre en una taula en lloc d'escriure-les:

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

## Respon als errors

Un gestor que genera un error rep la resposta `500`, i el servidor continua funcionant. El servidor escriu el mètode, el camí i l'error a stderr. Una ruta que no existeix rep `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Escolta en un port

`app:listen` inicia el servidor i espera peticions. No retorna fins que el programa s'atura. Fes servir un port lliure a la màquina, i un host al qual puguis arribar, com `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Obre `http://127.0.0.1:8080/` en un navegador, o executa `curl` contra ell. Atura el programa amb `Ctrl-C`.

## Què pot sortir malament

- Un port que fa servir un altre programa fa fallar `listen`. Tria un altre port, o atura el programa que l'usa.
- Una aplicació no té secret propi. Un middleware que n'necessita un, com `mw.flash` o `mw.encrypt_cookie`, el rep com a opció pròpia.
- Un cos de petició que no és JSON fa que `c:json_body` generi un error. El servidor respon `400` amb un missatge que diu que el cos no és JSON. Comprova el cos amb [`@std.schema`] abans d'usar-lo.

## Vegeu també

- [Crida una API HTTP](client.md): l'altre costat de les mateixes peticions.
- [Fes servir una base de dades](database.md): guardar el que responen els gestors.
