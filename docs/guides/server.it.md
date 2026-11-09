---
title: Servire HTTP
order: 150
---

# Servire HTTP

[`@std.http.server`] costruisce un'applicazione web: route che corrispondono a un metodo e a un percorso, gli handler che rispondono, e middleware che girano prima o dopo ogni richiesta. Questa guida costruisce una piccola applicazione, la prova senza rete e poi la serve.

## Aggiungere una route

Crea l'applicazione con `server.app()`. Ogni route è un metodo, come `app:get`, un percorso e un handler. Un segmento del percorso che inizia con `:` è un parametro, e l'handler lo legge con `c:param`:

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

L'handler restituisce la risposta. `c:text` risponde con testo, `c:html` con HTML e `c:json` con JSON.

## Leggere JSON da una richiesta

`c:json_body` decodifica il corpo di una richiesta come JSON. Imposta lo stato della risposta con `c:status` prima di rispondere:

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

## Leggere un corpo grande mentre arriva

`c:body` legge l'intero corpo prima di restituire il controllo, ed è la scelta giusta per un modulo o un documento JSON. Un upload che vuoi controllare, contare o scrivere su disco a pezzi richiede `stream_request_body = true` nelle opzioni dell'applicazione. Allora `c:body_reader` ti dà `read(n)`, che restituisce fino a `n` byte man mano che arrivano, e `nil` alla fine:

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

I limiti restano validi mentre il corpo arriva. Il server risponde `413` quando il corpo supera il `body_limit` dell'applicazione (4 MiB per impostazione predefinita; alza `limits.body_bytes` in `listen` per upload più grandi), e `408` quando il client smette di inviare. Un corpo si legge una sola volta: dopo `c:body_reader`, `c:body`, `c:form` e `c:bind` generano un errore.

## Scegliere i metodi e l'intestazione Server

Un'applicazione accetta i metodi standard (non `TRACE`) e risponde `501` a qualsiasi altro. Passa `methods` per accettarne meno: la lista è l'insieme completo, quindi devi nominare `HEAD` e `OPTIONS` se li vuoi. L'intestazione `Server` è disattivata per impostazione predefinita; `server_header = true` invia il `name` dell'applicazione:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Leggere i valori della query

`c:query` legge un valore della query string, e `c:query_int` lo legge come numero intero. Un valore predefinito si applica quando il valore manca:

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

## Servire file da una directory

`mw.static` risponde alle richieste di file in una directory. È un middleware, quindi lo aggiungi con `app:use`. Il suo primo argomento è la directory:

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

## Aggiungere middleware

Un middleware gira prima di ogni route e può cambiare la richiesta o la risposta. `mw.logger` scrive una riga per ogni richiesta, e `mw.request_id` aggiunge un identificatore a ogni risposta. Questo esempio conserva le righe del log in una tabella invece di scriverle:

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

## Rispondere agli errori

Un handler che genera un errore riceve la risposta `500`, e il server continua a girare. Il server scrive il metodo, il percorso e l'errore su stderr. Una route che non esiste riceve `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Ascoltare su una porta

`app:listen` avvia il server e attende le richieste. Non restituisce il controllo finché il programma non si ferma. Usa una porta libera sulla macchina, e un host raggiungibile, come `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Apri `http://127.0.0.1:8080/` in un browser, oppure usa `curl` su di esso. Ferma il programma con `Ctrl-C`.

## Cosa può andare storto

- Una porta usata da un altro programma fa fallire `listen`. Scegli un'altra porta, oppure ferma il programma che la usa.
- Un'applicazione non ha un segreto proprio. Un middleware che ne ha bisogno, come `mw.flash` o `mw.encrypt_cookie`, lo riceve come opzione propria.
- Un corpo di richiesta che non è JSON fa generare un errore a `c:json_body`. Il server risponde `400` con un messaggio che dice che il corpo non è JSON. Controlla il corpo con [`@std.schema`] prima di usarlo.

## Vedi anche

- [Chiamare un'API HTTP](client.md): l'altro lato delle stesse richieste.
- [Usare un database](database.md): salvare ciò che gli handler rispondono.
