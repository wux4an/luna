---
title: Servește HTTP
order: 150
---

# Servește HTTP

[`@std.http.server`] construiește o aplicație web: rute care se potrivesc cu o metodă și o cale, handler-ele care le răspund și middleware care rulează înainte sau după fiecare cerere. Acest ghid construiește o aplicație mică, o testează fără rețea și apoi o servește.

## Adaugă o rută

Creează aplicația cu `server.app()`. Fiecare rută este o metodă, cum ar fi `app:get`, o cale și un handler. Un segment de cale care începe cu `:` este un parametru, iar handler-ul îl citește cu `c:param`:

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

Handler-ul returnează răspunsul. `c:text` răspunde cu text, `c:html` cu HTML, iar `c:json` cu JSON.

## Citește JSON dintr-o cerere

`c:json_body` decodează corpul unei cereri ca JSON. Setează codul de stare al răspunsului cu `c:status` înainte să răspunzi:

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

## Citește un corp mare pe măsură ce sosește

`c:body` citește tot corpul înainte să returneze, ceea ce este potrivit pentru un formular sau un document JSON. Un upload pe care vrei să îl verifici, să îl numeri sau să îl scrii pe disc bucată cu bucată are nevoie de `stream_request_body = true` în opțiunile aplicației. Atunci `c:body_reader` îți dă `read(n)`, care returnează până la `n` octeți pe măsură ce sosesc și `nil` la final:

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

Limitele rămân valabile cât timp corpul este transmis. Serverul răspunde `413` când corpul depășește `body_limit` al aplicației (4 MiB implicit; mărește `limits.body_bytes` în `listen` pentru upload-uri mai mari), și `408` când clientul încetează să trimită. Un corp se citește o singură dată: după `c:body_reader`, `c:body`, `c:form` și `c:bind` ridică o eroare.

## Alege metodele și antetul Server

O aplicație acceptă metodele standard (nu `TRACE`) și răspunde `501` oricărei alte metode. Dă `methods` ca să accepte mai puține: lista este setul complet, deci trebuie să numești `HEAD` și `OPTIONS` dacă le vrei. Antetul `Server` este dezactivat implicit; `server_header = true` trimite `name` al aplicației:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Citește valorile din interogare

`c:query` citește o valoare din șirul de interogare, iar `c:query_int` o citește ca număr întreg. Când valoarea lipsește, se aplică o valoare implicită:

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

## Servește fișiere dintr-un director

`mw.static` răspunde cererilor pentru fișiere dintr-un director. Este middleware, deci îl adaugi cu `app:use`. Primul argument este directorul:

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

## Adaugă middleware

Middleware-ul rulează înainte de fiecare rută și poate schimba cererea sau răspunsul. `mw.logger` scrie o linie pentru fiecare cerere, iar `mw.request_id` adaugă un identificator la fiecare răspuns. Acest exemplu păstrează liniile de jurnal într-un tabel, în loc să le scrie:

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

## Răspunde la erori

Un handler care ridică o eroare primește răspunsul `500`, iar serverul rămâne pornit. Serverul scrie metoda, calea și eroarea pe stderr. O rută care nu există primește `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Ascultă pe un port

`app:listen` pornește serverul și așteaptă cereri. Nu revine până când programul se oprește. Folosește un port liber pe mașină și o adresă la care poți ajunge, cum ar fi `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Deschide `http://127.0.0.1:8080/` într-un browser, sau rulează `curl` pe el. Oprește programul cu `Ctrl-C`.

## Ce poate merge greșit

- Un port folosit de alt program face ca `listen` să eșueze. Alege alt port sau oprește programul care îl folosește.
- O aplicație nu are un secret propriu. Un middleware care are nevoie de o cheie, cum ar fi `mw.flash` sau `mw.encrypt_cookie`, o primește ca opțiune proprie.
- Un corp de cerere care nu este JSON face ca `c:json_body` să ridice o eroare. Serverul răspunde `400` cu un mesaj care spune că mesajul nu este JSON. Verifică corpul cu [`@std.schema`] înainte să îl folosești.

## Vezi și

- [Apelează un API HTTP](client.md): cealaltă parte a acelorași cereri.
- [Folosește o bază de date](database.md): stocarea a ceea ce răspund handler-ele.
