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
- A request body that is not JSON makes `c:json_body` raise an error. The server answers `400` with a message that says the body is not JSON. Check the body with [`@std.schema`] before you use it.

## See also

- [Call an HTTP API](client.md): the other side of the same requests.
- [Use a database](database.md): storing what the handlers answer with.
