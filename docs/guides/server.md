---
title: Serve HTTP
order: 150
---

# Serve HTTP

[`@std.http.server`] builds a web application: routes that match a method and a path, the handlers that answer them, and middleware that runs before or after each request. This guide builds a small application, tests it without a network, and then serves it.

## Add a route

Create the application with `server.app()`. Each route is a method, such as `app:get`, a path and a handler. A path segment that starts with `:` is a parameter, and the handler reads it with `c:param`:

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

The handler returns the answer. `c:text` answers with text, `c:html` with HTML and `c:json` with JSON.

## Read JSON from a request

`c:json_body` decodes the body of a request as JSON. Set the status of the answer with `c:status` before you answer:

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

## Read a large body as it arrives

`c:body` reads the whole body before it returns, which is right for a form or a JSON document. An upload that you want to check, count or write to disk piece by piece needs `stream_request_body = true` in the application's options. Then `c:body_reader` gives you `read(n)`, which returns up to `n` bytes as they arrive and `nil` at the end:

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

The limits still hold while the body streams. The server answers `413` when the body goes past the application's `body_limit` (4 MiB by default; raise `limits.body_bytes` in `listen` for bigger uploads), and `408` when the client stops sending. A body is read once: after `c:body_reader`, `c:body`, `c:form` and `c:bind` raise an error.

## Choose the methods and the Server header

An application takes the standard methods (not `TRACE`) and answers `501` to any other. Pass `methods` to take fewer: the list is the whole set, so it names `HEAD` and `OPTIONS` if you want them. The `Server` header is off by default; `server_header = true` sends the application's `name`:

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Read query values

`c:query` reads a value of the query string, and `c:query_int` reads it as a whole number. A default applies when the value is missing:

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

## Serve files from a directory

`mw.static` answers the requests for files in a directory. It is middleware, so add it with `app:use`. Its first argument is the directory:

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

## Add middleware

Middleware runs before each route and can change the request or the answer. `mw.logger` writes one line for each request, and `mw.request_id` adds an identifier to each answer. This example keeps the log lines in a table instead of writing them:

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

## Answer errors

A handler that raises an error gets the answer `500`, and the server keeps running. The server writes the method, the path and the error to stderr. A route that does not exist gets `404`:

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Listen on a port

`app:listen` starts the server and waits for requests. It does not return until the program stops. Use a port that is free on the machine, and a host that you can reach, such as `127.0.0.1`:

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Open `http://127.0.0.1:8080/` in a browser, or run `curl` against it. Stop the program with `Ctrl-C`.

## What can go wrong

- A port that another program uses makes `listen` fail. Choose another port, or stop the program that uses it.
- An application has no secret of its own. A middleware that needs a key, such as `mw.flash` or `mw.encrypt_cookie`, takes it as its own option.
- A request body that is not JSON makes `c:json_body` raise an error. The server answers `400` with a message that says the body is not JSON. Check the body with [`@std.schema`] before you use it.

## See also

- [Call an HTTP API](client.md): the other side of the same requests.
- [Use a database](database.md): storing what the handlers answer with.
