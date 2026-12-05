# Spec: `@std.http`

Status: **implemented** (2026-10-13; approved 2026-10-12). Built from the HTTP design session
(2026-10-07; round 4 map, tasks/archive/std-maps/std-4-network.md, decisions 9–14) and
from what `async`, `net`, `url`, `tls` and `compress` turned out to be;
the changes to the session's decisions (no HTTP/3, inherited sockets,
no OCSP stapling) were approved by the user.

## Objective

The best HTTP API there is, for clients and servers, with **Go's
rigidity**: a server that no client can hold, exhaust or confuse with
its defaults, a client that never waits forever or trusts what it was
not told to trust, and code that reads as blocking (one task per
connection, over `@std.async`).

Users and what success looks like:

- A script fetches a URL in one line and gets the body, the status or a
  clear `nil, message, code`, with or without `@std.async`.
- A service is written as routes and handlers, `function(c)`, with typed
  parameters, binding through `@std.schema`, central error handling and
  the middlewares a production service needs, and is tested without a
  network (`app:test`).
- The same program is a static binary (`luna build`) with nothing to
  install: TLS, HTTP/2, compression and its templates and files inside.

## Capability map (inside the module)

HTTP bundles capabilities that are tested apart; they are built in this
order, each one a milestone with its own checkpoint, all in this spec
(a module per side, as `@std.compress` has one per format: decision
16).

| id | Responsibility | Depends on |
|---|---|---|
| `http-core` | Status codes, errors, headers, cookies, dates, media types and negotiation, query and form bodies, multipart | url, mime, datetime |
| `http-h1` | HTTP/1.0 and 1.1 on the wire (llhttp): parsing, chunked bodies, trailers, `100-continue`, limits, request smuggling rules | http-core, net, tls |
| `http-client` | `@std.http.client`, `@std.http.jar`: pool, redirects, retries, cookie jars, proxies, decompression, streaming | http-h1, compress, json |
| `http-server` | `@std.http.server`: router, context, responses, listening, timeouts, shutdown, `app:test`, workers | http-h1, schema, template, log |
| `http-middleware` | `@std.http.middleware` | http-server, crypto |
| `http-realtime` | Server-sent events (both sides), WebSocket (server and client) | http-server, http-client |
| `http-h2` | HTTP/2 (nghttp2), server and client, by ALPN and prior knowledge | http-server, http-client |
| `http-acme` | `@std.http.acme`: certificates from an ACME CA (Let's Encrypt), renewed while serving | http-server, http-client, tls |

## Tech stack

- **llhttp 9.4.3** (MIT; Node's parser, the C release): HTTP/1.x
  requests and responses, in the native core's part `h1`.
- **nghttp2 1.70.0** (MIT): HTTP/2 framing, HPACK and flow control, in
  the part `h2` (its library only: no applications, no libev, no
  OpenSSL).
- WebSocket framing of our own (RFC 6455, `permessage-deflate` of RFC
  7692 with `@std.compress.deflate`), its masking and UTF-8 check in the
  part `ws`.
- Over `@std.async` (one task per connection), `@std.net` (sockets),
  `@std.tls` (HTTPS, ALPN), `@std.url` (URLs, queries), `@std.compress`
  (content encodings), `@std.json`, `@std.mime`, `@std.schema` (binding),
  `@std.template` (views), `@std.datetime` (HTTP dates), `@std.crypto`
  (cookies, JWT, ACME), `@std.log`, `@std.embed` (files in binaries).
- Versions are pinned in scripts/deps.lock by sha256 like every source;
  the numbers above are the latest releases at the time of writing and
  are checked again when each part starts.

## API

### The modules

A module per side, so a program carries only what it uses (decision
16):

```lua
local http = require("@std.http")                 -- what both sides share
local server = require("@std.http.server")
local client = require("@std.http.client")
local mw = require("@std.http.middleware")
local acme = require("@std.http.acme")
local jar = require("@std.http.jar")
```

| Module | What |
|---|---|
| `@std.http` | `http.status.*` (status codes by name), `http.error.*` (HTTP errors by name), `http.headers(t?)` (a headers value) |
| `@std.http.server` | `server.app(opts?)`, an application; `server.serve(addr, hosts, opts?)`, virtual hosts: one app per host on one listener |
| `@std.http.client` | `client.fetch(url, opts?)`, any request with the default client; `client.new(opts?)`, a configured client; `client.websocket(url, opts?)`, a WebSocket connection |
| `@std.http.jar` | `jar.new(opts?)`, a cookie jar for a client (`cookies`) or `app:test` |
| `@std.http.middleware` | the middlewares |
| `@std.http.acme` | `acme.tls(opts)`, certificates from an ACME CA for `listen`'s `tls` |

Nothing else is public. Internal pieces are `@std.http.internal.<part>`
and the native core `@std.http.native` (decision 6). Each module's
`std.` alias works (`require("std.http.client")`).

### Status codes (`http.status`)

```lua
http.status.ok                    --> 200
http.status.not_found             --> 404
http.status.unprocessable_content --> 422
http.status.text(404)             --> "Not Found"
http.status.is_informational(103), http.status.is_success(204), http.status.is_redirect(302),
http.status.is_client_error(404), http.status.is_server_error(503)
```

Every code of IANA's registry, named by its current reason phrase in
snake case (RFC 9110 renamed 413 `content_too_large` and 422
`unprocessable_content`); one name per code (decision 9).

### Errors (`http.error`)

An HTTP error is a value a handler returns (or raises); `on_error` turns
it into a response.

```lua
return http.error.not_found("no such user")              -- 404
return http.error.bad_request("page must be a number")   -- 400
return http.error.unauthorized()                         -- 401, message "Unauthorized"
return http.error.unprocessable_content("invalid input", {field = "email"})  -- 422 with details
return http.error.too_many_requests(nil, nil, {retry_after = 30})            -- 429 + Retry-After
return http.error.new(499, "client closed request")      -- any 4xx/5xx code
http.error.is(value)                                     --> true for an HTTP error
```

One function per 4xx and 5xx code of the registry:
`http.error.<name>(message?, details?, opts?)` → `{status, message,
details, headers, cause}` (`opts.headers`, `opts.cause`, `opts.retry_after`
for 429 and 503, `opts.allow` for 405). `tostring(err)` is
`"404 Not Found: no such user"`.

### Server: applications and routes

```lua
local app = server.app()
app:get("/", function(c) return c:text("hello, luna") end)
assert(app:listen(":8080"))
```

**Paths** (Fiber's syntax):

```lua
app:get("/users/:id", h)                  -- c:param("id")
app:get("/users/:name?", h)               -- optional: /users and /users/ana
app:get("/files/*", h)                    -- greedy, may be empty: c:param("*")
app:get("/docs/+", h)                     -- greedy, at least one character: c:param("+")
app:get("/flights/:from-:to", h)          -- /flights/LAX-SFO
app:get("/plants/:genus.:species", h)     -- /plants/prunus.persica
```

**Constraints**: a parameter that does not satisfy them makes the route
not match (the next route is tried, else 404).

```lua
app:get("/users/:id<int>", h)
app:get("/age/:n<range(18,120)>", h)
app:get("/code/:c<len(6);alpha>", h)               -- several, separated by ;
app:get("/archive/:day<datetime(%Y-%m-%d)>", h)
app:get("/tags/:t<pattern(^[a-z-]+$)>", h)         -- a Lua pattern
app:get("/tags/:t<regex(^[a-z-]+$)>", h)           -- PCRE2, when the program loaded @std.regex
app:constraint("ulid", function(value, arg) return #value == 26 end)
```

Built in: `int`, `float`, `bool`, `alpha`, `uuid`, `minlen(n)`,
`maxlen(n)`, `len(n)`, `min(n)`, `max(n)`, `range(a,b)`,
`datetime(format)` (`%Y %m %d %H %M %S`), `pattern(p)` (a Lua pattern),
`regex(re)` (decision 24).

**Methods, handlers and chains**:

```lua
app:get(path, ...)  app:post  app:put  app:patch  app:delete  app:head  app:options
app:all("/ping", h)                                 -- every method
app:add({"GET", "POST"}, "/form", h)
app:get("/admin", mw.basic_auth({...}), h)          -- middlewares before the handler, for this route
app:route("/events"):get(list):post(create):delete(clear)
```

`GET` routes answer `HEAD` too (without a body) unless a `HEAD` route
exists. A path that exists with other methods answers **405** with
`Allow`; `OPTIONS` without a route answers 204 with `Allow`.

**Names and URLs**:

```lua
app:get("/users/:id<int>/posts/:post", show_post):name("post.show")
app:url_for("post.show", {id = 7, post = "hello"}, {query = {ref = "rss"}})
--> "/users/7/posts/hello?ref=rss"   (parameters checked against their constraints, percent-encoded)
```

**Groups, mounts, domains, hosts**:

```lua
local api = app:group("/api/v1", mw.cors())             -- a router under a prefix, with its middlewares
api:get("/users", list_users)
local blog = app:group("/blog")
blog:get("/", blog_index):name("blog.index")
app:mount("/admin", admin_app)                          -- another server.app(), its middlewares and errors kept

local tenant = app:domain(":tenant.example.com")        -- routes for hosts that match
tenant:get("/", function(c) return c:text("hello, " .. c:domain_param("tenant")) end)

server.serve(":8080", {
    ["api.example.com"] = api_app,
    ["*.example.com"] = tenant_app,
    ["*"] = site_app,                                   -- the rest (without it: 421)
}, {timeouts = {...}})                                  -- listen options
```

**Not found, trailing slash, case**:

```lua
app:not_found(function(c) return c:status(404):render("404.lt") end)
server.app({strict_routing = false, case_sensitive = false})   -- the defaults: /Foo/ is /foo
app:pre(mw.trailing_slash({redirect = true}))                -- before the router
```

**Inspecting**: `app:routes()` → `{method, path, name}` per route, in
order; `app:remove_route(path, method?)`.

### The context (`c`)

A new table per request: what a handler keeps stays valid after it
returns (decision 13 of the map).

The context is documented as the class `std.http.context` (declared in `server.lua`, whose methods are the
ones of `internal/context.lua`): every method has docs and an example, `luna doc std.http.context` lists them,
and the `_` fields (`c._params`…) are the server's, not API (2026-12-05).

**Request**

```lua
c:method()  c:path()  c:original_url()  c:full_url()  c:base_url()    -- base: "https://example.com"
c:protocol()     --> "HTTP/1.1", "HTTP/2"
c:scheme()       --> "http" | "https"   (behind a trusted proxy, its X-Forwarded-Proto)
c:secure()       --> TLS (or a trusted proxy's https)
c:host()  c:hostname()  c:port()
c:subdomains(offset?)   --> {"tobi", "ferrets"} for tobi.ferrets.example.com (offset 2: drops 2 labels)
c:ip()           --> the client's address under the trust rules (listen's `proxy`), never a header as is
c:ips()          --> the forwarded chain, only from trusted proxies
c:is_from_local()  c:xhr()  c:user_agent()  c:referer()
c:route()        --> {method, path, name} of the route that matched (path with the group's prefix)
c.locals         -- this request's data, for the next handlers (c.locals.user = user)
c.app            -- the application (c.app.state: shared by every request)
```

**Parameters, query, headers, cookies**

```lua
c:param("id")                      -- string, or nil
c:param_int("id")                  -- also param_float, param_bool
c:query("q", "")                   -- with a default
c:query_int("page", 1)             -- also query_float, query_bool
c:queries()                        -- every one: {tag = {"a", "b"}} for repeated keys
c:header("X-Token")  c:headers()   -- a headers value (below)
c:cookie("session")  c:cookies()
```

A typed getter whose value is present but malformed **raises** a 400
error (`http.error.bad_request("query 'page': an integer expected")`),
caught like a returned one; absent, it returns the default or `nil`
(decision 10).

**Negotiation**

```lua
c:accepts("json", "html")          --> the client's preferred of these, or nil
c:accepts_encodings("br", "gzip")  c:accepts_languages("es", "en")  c:accepts_charsets("utf-8")
c:is("json")                       --> the request's Content-Type is that type ("form", "multipart", a MIME type)
c:media_type()  c:charset()

return c:format({
    json = function() return c:json(user) end,
    html = function() return c:render("user.lt", {user = user}) end,
    text = function() return c:text(user.name) end,
})                                 -- 406 when the client accepts none of them
```

**The body and binding**

```lua
local NewUser = schema.table({
    name = schema.string({min = 1}),
    email = schema.string({pattern = "^[^@]+@[^@]+$"}),
})
local user = c:bind(NewUser)                     -- from the body: JSON, urlencoded or multipart by Content-Type
local q = c:bind(Search, {from = "query"})       -- "body", "query", "params", "header", "cookie", "form"
local all = c:bind(Input, {from = "all"})        -- params → body → query → header → cookie
c:body()                                         -- the raw body (a string)
c:json_body()                                    -- decoded, or raises 400
c:form()                                         -- urlencoded or multipart fields: {name = "…", tags = {"a", "b"}}
local avatar = c:form_file("avatar")             -- {filename, type, size, read(), save(path)}
c:form_files("photos")                           -- every file of a field
```

`c:bind` validates with `@std.schema` (a schema table is required:
never a table of the application's own), returns the value or raises a
422 whose details list every `{path, message}`; unknown fields are
dropped, or are errors with `strict = true` in the schema. With
`server.app({stream_request_body = true})` a handler can take the body in
pieces as it arrives: `c:body_reader()` gives `read(n)` and `chunks()`
(decision 43).

**Responses** are values: a handler returns one.

```lua
return c:text("hi")
return c:html("<h1>hi</h1>")
return c:json(value)
return c:xml(element)                                   -- @std.xml's encoder
return c:send(data)                                     -- bytes, with the type set before (c:type)
return c:status(201):json(user)
return c:status(204):empty()
return c:send_file("report.pdf")                        -- type by extension, ranges, ETag, Last-Modified
return c:download("report.pdf", "report-2026.pdf")      -- Content-Disposition: attachment
return c:stream(function(write) for chunk in source do write(chunk) end end)
return c:sse(function(send) send({event = "tick", id = 1, data = "…"}) end)
return c:render("page.lt", {user = user})               -- @std.template, with layouts (app's views)
return c:redirect("/login")                             -- 303 by default
return c:redirect("/new-home", http.status.moved_permanently)
c:early_hints({"</app.css>; rel=preload; as=style"})    -- a 103 before the response (HTTP/1.1 and 2)
c:set_header("Cache-Control", "no-store")  c:append_header("Vary", "Accept")  c:vary("Accept-Language")
c:type("json")  c:links({next = "/p/3", last = "/p/9"})  c:attachment("data.csv")
c:set_cookie("session", token, {http_only = true, secure = true, same_site = "lax", max_age = 3600})
c:clear_cookie("session")
c:fresh()                                               -- the client's cached copy is current (If-None-Match…)
c:range(size)                                           -- the ranges asked for, checked, or a 416 error
return c:drop()                                         -- close without answering (abuse)
```

A handler that returns nothing, and has not started a stream, is a bug:
a 500, and the log says which route (decision 11).

**Redirects with flash messages** (`mw.flash`'s key keeps them in an
encrypted cookie; the application has no secret of its own, decision 44):

```lua
return c:redirect():route("user.show", {id = 7})
return c:redirect():back("/")                           -- to the Referer, only if it is the same origin
return c:redirect():with("error", "wrong password"):with_input():back("/login")
c:flash("error")        -- "wrong password", once
c:old_input("email")    -- what the form had (never fields named like passwords, never files)
```

### Middleware

`function(c, next)`: `next()` runs the rest and returns its response
(a value the middleware may change), or the middleware returns its own
response or an error and the chain stops.

```lua
local mw = require("@std.http.middleware")
app:use(function(c, next)
    local started = time.monotonic()
    local response = next()
    response.headers:set("X-Response-Time", ("%.1fms"):format((time.monotonic() - started) * 1000))
    return response
end)
app:use("/api", mw.key_auth({header = "X-API-Key", validate = check_key}))   -- only under /api
app:pre(mw.rewrite({["/old/*"] = "/new/$1"}))                              -- before the router
app:use(mw.skip(mw.logger(), function(c) return c:path() == "/health" end))
```

| Group | Middlewares |
|---|---|
| Basics | `logger` (common, combined, JSON through `@std.log`), `recover`, `request_id`, `response_time`, `timeout`, `body_limit`, `skip` |
| Security | `helmet` (CSP, HSTS, frame, referrer, …), `cors` (preflight, credentials, origins by function), `csrf` (decision 15), `host_authorization`, `encrypt_cookie` |
| Authentication | `basic_auth`, `key_auth`, `jwt` (HS, RS, ES, EdDSA with `@std.crypto`), `session` (stores: memory, file; the store contract for `@std.sql`'s) |
| Traffic | `limiter` (fixed or sliding window, by key), `idempotency` (Idempotency-Key), `cache` (responses, by key, `Cache-Control` aware), `etag` |
| Content | `compress` (br, zstd, gzip, deflate by `Accept-Encoding`), `decompress` (request bodies, with the body limit), `static` (a directory or an `@std.embed` file system: index, SPA fallback, ranges, precompressed `.br`/`.gz`/`.zst`, optional listing), `favicon` |
| Routes | `rewrite`, `redirect`, `trailing_slash`, `method_override` (forms only, POST to PUT/PATCH/DELETE) |
| Operation | `healthcheck` (liveness, readiness, startup), `metrics` (Prometheus text format), `proxy` (reverse proxy, WebSocket too, round robin / least connections / hash, health checks, retries), `paginate`, `body_dump` |

Each middleware's options are in its LuaLS annotations, with an example;
every default is the safe one (e.g. `cors` allows no origin until told).

### Application options, hooks and state

```lua
local app = server.app({
    name = "notes",                   -- the banner, and the Server header's value (default "luna") with server_header = true
    server_header = false,            -- Server: <name> on the application's answers (decision 45)
    strict_routing = false, case_sensitive = false,
    methods = nil,                    -- accepted methods (others: 501); nil = the standard ones, TRACE off (decision 46)
    body_limit = "4MB",               -- 413 past it
    views = "views",                  -- c:render: a directory, or an @std.embed file system
    layout = nil,                     -- the default layout of c:render
    helpers = {},                     -- names visible in every view
    stream_request_body = false,     -- c:body_reader(): the body in pieces (decision 43)
})

app:on("route", function(route) end)          -- each route added (OpenAPI, docs)
app:on("listen", function(info) end)          -- {addresses, tls, http2, workers}
app:on("shutdown", function() db:close() end) -- after the last request ("pre_shutdown": before draining)
app:on("worker", function(worker) end)        -- each worker process (workers > 1)
app:on("mount", function(parent) end)
app:on_error(function(c, err) ... end)
app.state.db = db                             -- shared by every request of this app
```

Sizes are bytes or strings with `KB`, `MB`, `GB` (powers of 1024, as
nginx and Fiber read them); durations are seconds.

### Errors, centrally

```lua
app:on_error(function(c, err)
    if http.error.is(err) then
        return c:status(err.status):json({error = err.message, details = err.details})
    end
    log.error("handler failed", {path = c:path(), request_id = c.locals.request_id, error = tostring(err)})
    return c:status(500):json({error = "internal error"})
end)
```

Without `on_error`: an HTTP error answers with its message (JSON if the
client accepts JSON, else text) and its headers; any other error (a
bug) answers a bare 500 and logs the error with its traceback. An error
after the response started (a stream) closes the connection: a partial
response is never made to look complete.

### Listening

```lua
assert(app:listen(":8443", {
    tls = {cert = "cert.pem", key = "key.pem"},   -- @std.tls's server options (certs by SNI, client_auth…)
    -- or tls = acme.tls({domains = {"example.com"}, email = "ops@example.com", cache = "certs/"})
    http2 = true,
    workers = 1,                    -- processes; 0 = one per core
    timeouts = {header = 10, read = 30, write = 30, idle = 60, handler = nil},
    limits = {header_bytes = "64KB", header_count = 100, url_bytes = "8KB", body_bytes = "4MB",
              multipart_files = 16, multipart_file_bytes = "32MB", websocket_message_bytes = "1MB"},
    max_connections = 10000,
    proxy = {trusted = {"10.0.0.0/8"}, header = "X-Forwarded-For"},   -- whom to believe for c:ip()
    keepalive = true,
    shutdown_timeout = 15,          -- INT/TERM: stop accepting, finish what runs, close
    banner = true,                  -- the start summary with the routes (only on a terminal)
}))
app:listen("127.0.0.1:8080")  app:listen("[::1]:8080")  app:listen(8080)  app:listen("unix:/run/notes.sock")
app:listen({":80", ":443"}, opts)   -- several addresses
```

`listen` returns `true` after a graceful shutdown, or `nil, message,
code` (`address_in_use`, `permission`…); it loads `@std.async` (a server
is concurrent) and can run in a task. `app:shutdown(timeout?)` stops it
from code.

### Tests without a network

```lua
local res = app:test({method = "POST", path = "/users", json = {name = "Ana", email = "ana@x.org"}})
test.eq(res.status, http.status.created)
test.eq(res:json().name, "Ana")
test.eq(res.headers["content-type"], "application/json; charset=utf-8")
```

`app:test(request, opts?)` runs the request through the same parser,
middlewares and writer as a real connection (an in-memory transport),
and returns a client response; `opts.cookies` (a jar) keeps cookies across calls
(sessions, flash).

### WebSocket and server-sent events

```lua
app:websocket("/chat", function(ws)
    local message = ws:receive()                 -- text or binary; nil, message, code when closed
    while message do ws:send("echo: " .. message) message = ws:receive() end
end, {protocols = {"chat.v1"}, origins = {"https://example.com"}, compress = true})

local ws = assert(client.websocket("wss://example.com/chat", {protocols = {"chat.v1"}}))
ws:send("hi")  ws:send(bytes, {binary = true})  ws:receive({timeout = 5})  ws:ping()  ws:close(1000, "bye")
for message in ws:messages() do ... end          -- in the main code; in a task, call ws:receive by hand

local res = assert(client.fetch(url, {stream = true}))
local event = res:event()                        -- server-sent events: {event, data, id, retry}
```

### Client: `client.fetch` for every request

```lua
local res, err, code = client.fetch("https://api.github.com/repos/lua/lua")
if not res then print(err, code) return end
print(res.status, res.ok, res:json().stargazers_count)

local res = assert(client.fetch("https://api.example.org/users", {
    method = "POST",
    json = {name = "Ana"},             -- or body = "…" | a reader | a function, form = {…}, multipart = {…}
    headers = {Authorization = "Bearer " .. token},
    query = {notify = true},
    timeout = 5,                       -- the whole request; 30 by default, never infinite
}))
```

A response: `res.status`, `res.ok` (2xx), `res.headers`, `res.url` (after
redirects), `res.redirected`, `res.version`, `res:body()`, `res:text()`
(decoded by its charset to UTF-8), `res:json()`. A status of 4xx or 5xx is
a response, not an error. By default the whole body is read before
`fetch` returns (at most `max_response_bytes`, 64 MiB): with `stream =
true`, `res:read(n)`, `res:chunks()`, `res:lines()`, `res:event()` and
`res:close()` (which must be called, or the body read to the end).

Error codes: `not_found` (no such host), `refused`, `timeout`, `reset`,
`unreachable`, `certificate`, `tls`, `too_long` (the response's limit),
`redirects` (too many), `invalid` (a malformed response), `closed`.

```lua
local github = client.new({
    base_url = "https://api.github.com",
    headers = {Accept = "application/vnd.github+json", ["User-Agent"] = "notes"},
    timeout = 10,
    retry = {max = 3, on = {502, 503, 504, "timeout"}, backoff = "exponential"},   -- idempotent methods only
    redirects = 5,
    cookies = jar.new(),                     -- or jar.new({file = "cookies.json"}): kept on disk
    tls = {ca = "corp-ca.pem"},              -- @std.tls's client options; insecure only when asked
    proxy = "env",                           -- HTTP_PROXY/HTTPS_PROXY/NO_PROXY; a URL; false
    log = log.named("http"),                 -- each request to a @std.log logger, without secrets
})
github:before(function(req) req.headers:set("X-Trace", trace_id()) end)
github:after(function(res) metrics.observe(res) end)
local repo = assert(github:fetch("/repos/lua/lua")):json()
```

Concurrency is `@std.async`'s: `async.all(function() return
client.fetch(a) end, function() return client.fetch(b) end)`.

### Headers values

`res.headers`, `c:headers()` and a response's `headers` are headers
values: case-insensitive (`h["content-type"]` and `h["Content-Type"]`
are one), `h:get(name)`, `h:all(name)` (every value), `h:set`,
`h:add`, `h:remove`, `h:pairs()`. Indexing joins repeated values with
`", "` (RFC 9110), except `Set-Cookie`, which gives the first (`all`
gives each). Options take plain tables (`{Accept = "…"}`, a list for
several values). Names and values with CR, LF or NUL raise.

### Configuration, every default

```lua
server.app({
    name = nil, server_header = false, strict_routing = false, case_sensitive = false,
    methods = nil, body_limit = "4MB", views = "views", layout = nil, helpers = {},
    stream_request_body = false,
})

app:listen(addr, {
    tls = nil, http2 = true, workers = 1,
    timeouts = {header = 10, read = 30, write = 30, idle = 60, handler = nil},
    limits = {header_bytes = "64KB", header_count = 100, url_bytes = "8KB", body_bytes = "4MB",
              multipart_files = 16, multipart_file_bytes = "32MB", websocket_message_bytes = "1MB"},
    max_connections = 10000, proxy = {trusted = {}, header = nil},
    keepalive = true, shutdown_timeout = 15, reload_signal = "HUP", banner = true,
})

client.new({
    base_url = nil, headers = {}, query = {},
    timeout = 30, connect_timeout = 10,
    retry = {max = 0, on = {502, 503, 504, "timeout", "refused"}, backoff = "exponential", max_delay = 30},
    redirects = 10, cookies = nil,
    tls = {}, proxy = "env", pool = {per_host = 16, idle = 90},
    http2 = true, max_response_bytes = "64MB", decompress = true, log = nil,
    unix = nil,                       -- a socket path: every request goes there (Docker's API)
})
```

## Behavior

### Guarantees of a server with its defaults

1. **No connection can hold the server**: reading the headers, reading
   the body, writing and idling each have a timeout; a client that
   trickles bytes is closed when its phase ends (slowloris).
2. **No request can exhaust memory**: limits on the request line,
   headers (count and bytes), body (413), multipart files, WebSocket
   messages, decompressed request bodies; `c:body()` keeps at most the
   body limit in memory, and multipart uploads are parsed as they arrive
   with files past 1 MB spooled to temporary files, never one growing
   string; `max_connections` bounds the rest.
3. **A handler that fails affects no other request**: each connection
   is a task, errors become responses or a closed connection.
4. **Shutdown cuts no one**: INT/TERM stop accepting, let running
   requests finish (up to `shutdown_timeout`), close idle connections,
   send HTTP/2 GOAWAY, then return.
5. **No partial response looks complete**: an error after the headers
   went out closes the connection (HTTP/1.1) or resets the stream
   (HTTP/2).
6. **The client's address is never a header taken as is**: `c:ip()` is
   the peer's address unless `proxy.trusted` lists it; then the header
   chain is walked from the right, skipping trusted addresses.

### HTTP/1.x on the wire

- Requests and responses parsed by llhttp in its strict mode: no lenient
  flags. A request with both `Content-Length` and `Transfer-Encoding`, two
  different `Content-Length`s, a `Transfer-Encoding` that does not end in
  `chunked`, whitespace before a colon, bare CR or LF, or an obsolete
  line folding is refused with 400 and the connection closed (request
  smuggling).
- Keep-alive by default (1.1), `Connection: close` honored; pipelined
  requests are answered in order. `Expect: 100-continue` is answered
  only when the handler reads the body (or by a limit's 417/413 before
  it). Chunked bodies and trailers both ways.
- Response headers are generated, never copied from input: CR, LF and
  NUL in a header name or value raise in the handler (response
  splitting).
- `Date` on every response; `Server` only when asked (`server_header`, decision 45).

### HTTP/2

- With TLS, offered by ALPN (`h2`, then `http/1.1`); without TLS, only by
  prior knowledge (`h2c` with `http2 = "h2c"`): RFC 9113 deprecated the
  `Upgrade: h2c` mechanism, so it is not implemented.
- nghttp2's defenses on: rapid reset (CVE-2023-44487) and CONTINUATION
  floods bounded, header list size from `limits.header_bytes`,
  concurrent streams 100, flow-control windows bounded, SETTINGS and
  PING floods closed.
- Server push is not implemented (browsers removed it); 103 Early Hints
  replace it.
- The client uses HTTP/2 when the server offers it, one connection per
  origin with multiplexed requests (`http2 = false` to keep HTTP/1.1,
  `http2 = "h2c"` for prior knowledge without TLS).

### Client

- **Timeouts**: `timeout` bounds the whole request (DNS, connect, TLS,
  sending, the response's headers, and the body when it is not
  streamed); `connect_timeout` bounds each connection attempt. There is
  no way to wait forever.
- **Redirects**: 301, 302, 303 turn a POST into a GET without body; 307
  and 308 keep the method and body (a body given as a reader cannot be
  replayed: the redirect is returned). A redirect to another origin
  drops `Authorization`, `Cookie` and `Proxy-Authorization`. More than
  `redirects` is `nil, message, "redirects"`.
- **Retries**: only idempotent methods (GET, HEAD, OPTIONS, PUT, DELETE,
  TRACE) unless `retry.methods` says otherwise or the request carries an
  `Idempotency-Key`; exponential backoff with full jitter, capped by
  `max_delay` and the request's `timeout`; `Retry-After` honored up to
  `max_delay`.
- **Pool**: keep-alive connections per origin (`pool.per_host`, closed
  after `pool.idle` seconds); a connection whose response was not read
  to the end is closed, never reused.
- **Decompression**: `Accept-Encoding` lists gzip and the formats the
  program loaded (decision 17) unless the request sets its own; the
  body is decoded within `max_response_bytes` (a bomb is `too_long`).
- **Cookies** (with a jar): RFC 6265 rules, `Domain` refused for public suffixes
  (Mozilla's Public Suffix List, pinned in scripts/deps.lock), `Secure`
  cookies only over HTTPS, `__Host-` and `__Secure-` prefixes enforced.
- **Proxies**: HTTP (`CONNECT` for HTTPS) and SOCKS5, from `proxy` or
  the environment (`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY`;
  never `HTTP_PROXY` when `REQUEST_METHOD` is set, as Go does against
  httpoxy).
- **Logs** (`log`, a @std.log logger): method, URL without its query's values,
  status, time; `Authorization`, `Cookie`, `Set-Cookie` and
  `Proxy-Authorization` never appear.
- Without `@std.async` every wait blocks (as `@std.net`); in tasks the
  others run meanwhile.

### WebSocket

- RFC 6455 on HTTP/1.1 (`Upgrade`); over HTTP/2 (RFC 8441) is not
  implemented: clients fall back to HTTP/1.1.
- The server checks `Origin` against `origins` (same origin by default:
  cross-site WebSocket hijacking), the client masks every frame and
  checks `Sec-WebSocket-Accept`.
- Messages are bounded (`websocket_message_bytes`, also after
  `permessage-deflate`'s inflation), text is checked as UTF-8, control
  frames are answered (ping → pong) and closing is the RFC's handshake
  with a timeout. A ping every 30 s (configurable) closes a dead peer.

### Workers and reloads

- `workers = N` (0: one per core) starts N processes of the same
  program (`env.executable()` with the same arguments and a variable
  that marks the worker); the first process supervises: it restarts a
  worker that dies, and forwards INT/TERM (graceful) to all.
- The supervisor opens the listening sockets
  and the workers inherit them, instead of each worker binding its own
  with `SO_REUSEPORT`: closing a `SO_REUSEPORT` socket resets the
  connections still waiting in its queue, so a reload would drop
  clients. With inherited sockets, `reload_signal` (HUP) starts new
  workers and then drains the old ones, losing nothing. The same path
  serves systemd's socket activation (`LISTEN_FDS`).

### ACME (`@std.http.acme`)

- RFC 8555 against Let's Encrypt (`directory` for others, `staging =
  true` for its staging CA): an ECDSA P-256 account key and certificate
  keys, challenges HTTP-01 (the server answers on port 80 itself) and
  TLS-ALPN-01 (on 443, `acme-tls/1`), certificates and keys cached in
  `cache` (private files, 0600), renewed in the background when ACME
  Renewal Information (RFC 9773) says so or at two thirds of their
  life, and swapped into the running server without a restart.

### Errors

The convention of every `@std` module: `nil, message, code` for what
fails at run time (the client's codes above; the server's `listen`),
argument errors raise (an unknown option, a malformed route, a
constraint that does not exist, a header with CR/LF). Messages start
with `http.<function>:`.

## Technical design

- **Files**: `src/std/http/http.lua` (`@std.http`), `server.lua`,
  `client.lua`, `middleware.lua` and `acme.lua` (the other public
  modules), and the internal parts as submodules `@std.http.internal.<part>` (`status`, `errors`,
  `headers`, `cookies`, `body`, `multipart`, `h1`, `h2`, `client`,
  `pool`, `jar`, `router`, `context`, `server`, `workers`, `ws`,
  `sse`, `acme`, and one file per middleware group), each a file
  `src/std/http/internal/<part>.lua`.
- **Native core** `@std.http.native` (an empty entry, as compress's) with
  parts: `h1` (llhttp: a parser object fed with what a connection read,
  answering events and positions), `h2` (an nghttp2 session in steps:
  bytes in, frames and events out, bytes to send), `ws` (masking and
  UTF-8 checking), `psl` (the Public Suffix List as a compact table,
  generated at build time; required only by `@std.http.jar`).
  Statics with names unique in the module (AGENTS.md's gotcha on `ld -r`).
- **One connection pipeline** for HTTP/1 and HTTP/2: the protocol layer
  produces request values and consumes response values; the router,
  context and middlewares never know the version. `app:test` uses the
  HTTP/1 layer over an in-memory transport, so tests cross the parser.
- **The router** is a radix tree per method, static segments before
  parameters before wildcards, built when routes are added; matching is
  linear in the path's length. Constraints are compiled once.
- **Bodies** never grow one string: chunks in lists (as `@std.net`'s
  buffer), files on disk past 1 MB, every limit checked before data is
  kept.
- **Extensions to finished modules** this spec needs (each a task of the
  plan, with its tests and spec update):
  - `@std.tls`: certificates replaced in a running server (ACME), a
    certificate chosen after ALPN (`acme-tls/1`), and certificate
    signing requests and self-signed certificates in the crypto core
    (Mbed TLS's `x509write`, enabled in `mbedtls_config.h`).
  - `@std.net`: a listener from an inherited descriptor
    (`net.tcp.from_fd`, `net.unix.from_fd`).
  - `@std.process`: descriptors passed to a child (`spawn`'s `files`).
  - The runtime and `luna build`: `@std.<x>.internal.*` can be required
    only from `@std` code and have no `std.` alias (as cores).

## Commands

```
xmake                                   # fetches llhttp, nghttp2 and the PSL (scripts/deps.lock), builds luna
sh tests/run.sh std:http                # every http test, also as binaries
sh tests/run.sh cross:http              # arm64 and rv64 binaries under qemu
luna test tests/std/http_server_test.lua   # one file while working
sh tests/std/http_data/interop.sh       # by hand: curl, h2spec, Autobahn and Pebble in Alpine containers
```

## Project structure

```
src/std/http/{http,server,client,middleware,acme}.lua   the public modules (the API and its annotations)
src/std/http/internal/*.lua           the parts (@std.http.internal.<part>)
src/std/http/native.c                 the core's entry; h1.c, h2.c, ws.c, psl.c its parts
src/std/http/build.conf               llhttp's and nghttp2's defines
src/std/http/deps/{llhttp,nghttp2,psl}/   fetched
tests/std/http_*_test.lua             one file per capability (core, h1, client, router, context,
                                      server, middleware, ws, sse, h2, acme)
tests/std/http_data/                  fixtures: raw requests (smuggling corpus), multipart bodies,
                                      views, static files; interop.sh (manual, docker)
tests/build/fixtures/stdhttp*/        binaries: a client-only, a server, sizes checked
```

## Code style

Every public function carries LuaLS annotations and an example, as the
other modules:

```lua
---Answers with `value` encoded as JSON (`application/json; charset=utf-8`).
---
---```lua
---app:get("/users/:id<int>", function(c)
---    local user = users[c:param_int("id")]
---    if not user then return http.error.not_found("no such user") end
---    return c:json(user)
---end)
---```
---@param value any
---@return std.http.response
function Context:json(value)
```

## Testing strategy

- `@std.test` files under `tests/std/`, one per capability, loopback
  only (no test needs the internet), every one also run as a binary on
  the three targets (`binaries.sh`). The server is tested with the
  client of this module and with raw sockets (`@std.net`) for what a
  well-behaved client never sends.
- **Wire**: a corpus of request smuggling and malformed messages (the
  cases of RFC 9112 §6.3 and published smuggling research), each refused
  with its status; limits and each timeout hit on purpose (a client that
  trickles, one that never reads).
- **Router**: every path form and constraint, precedence, 404/405,
  `url_for` round trips, a property test of generated routes and paths.
- **Client**: redirects (every code, cross-origin header stripping),
  retries with fake time, the pool (reuse, a half-read body never
  reused), cookies with PSL cases, proxies (HTTP CONNECT and SOCKS5
  servers written in the test), decompression bombs.
- **HTTP/2**: client and server of this module, flood and rapid-reset
  cases written with raw frames.
- **WebSocket**: handshake failures, fragmentation, control frames,
  close codes, limits, `permessage-deflate`; a subset of the Autobahn
  cases transcribed.
- **ACME**: a small ACME CA written in the test (with `@std.http`
  itself) for the flows; Pebble (Let's Encrypt's test CA) by hand in
  `interop.sh`.
- **Interop by hand** at the milestone checkpoints: curl (HTTP/1.1, h2,
  h2c), h2spec (the HTTP/2 conformance suite), Autobahn's fuzzing
  client, Pebble, in Alpine containers (as compress's `interop.sh`).
- **Size and speed**: binaries of a client-only and a server program
  measured with `-O size` and recorded; a benchmark (`*_bench.lua`) of
  requests per second on loopback.

## Boundaries

- Always: safe defaults (timeouts, limits, trust, TLS verification);
  every limit enforced before data is kept; a test for each refusal;
  the strict parser.
- Ask first: lenient parsing for a legacy client;
  anything that executes or loads code from a request; a new third-party
  library.
- Never: a reused context; `X-Forwarded-For` trusted without
  configuration; `insecure` TLS by default; a response that hides an
  error behind a 200; a second copy of zlib, zstd or Mbed TLS.

## Success criteria

1. `client.fetch` of an HTTPS URL works in a script without `@std.async`
   and in tasks, through HTTP/1.1 and HTTP/2, on the three targets.
2. A hello-world server answers 1,000 concurrent keep-alive clients
   on loopback, and serves 10,000 requests per second in one worker on
   the development machine, or as close to it as the hot path allows
   (the number recorded with the benchmark, with what limits it).
3. Every case of the smuggling corpus is refused; every timeout and
   limit of the defaults is reached in a test and the server goes on.
4. h2spec passes against the server, and curl talks to it in HTTP/1.1,
   h2 and h2c (by hand, `interop.sh`).
5. An app's routes, middlewares and errors behave the same through
   `app:test`, HTTP/1.1 and HTTP/2 (the same tests run on the three).
6. A certificate is obtained from Pebble and renewed while serving.
7. Sizes recorded: a client-only binary and a server binary with
   `-O size`.

## Decisions

From the map (tasks/archive/std-maps/std-4-network.md): 10 (namespaces: `http.status`,
`http.error`; no `get`/`post` shortcuts: every request is `fetch`), 11 (the
whole first version), 12 (the libraries), 13 (one handler type, fresh
contexts, errors as values, `function(c, next)`), 14 (Go's rigidity).

Proposed here:

1. **The session's API, with names made unambiguous**: `c:file` was both
   an uploaded file and a file to send: they are `c:form_file` and
   `c:send_file`; the response's headers are `c:set_header`/
   `c:append_header` (Fiber's `Set` read as setting anything); the JSON
   body is `c:json_body` (`c:json` answers).
2. **One function per thing** (the SQL session's rule, decision 21):
   `app:prefix` is `app:group(prefix)`; `c:full_path` is
   `c:route().path`; `c:is_json`/`is_form`/`is_multipart` are
   `c:is(type)`; `c:accepts_json`/`html`/`event_stream` are
   `c:accepts(...)`; `c:inline` is `c:send_file`; `c:location` is
   `c:set_header("Location", …)`; `c:stale` is `not c:fresh()`;
   `app:remove_route_by_name` is gone; signed cookies are the
   encrypted ones (`encrypt_cookie`), which also authenticate.
3. **No HTTP/3** (the user's choice, replacing the map's decision 11):
   ngtcp2 (QUIC) needs a TLS library with QUIC's hooks (the handshake's
   secrets and transport parameters); its backends are quictls, GnuTLS,
   BoringSSL/aws-lc, picotls, wolfSSL, LibreSSL and OpenSSL, not Mbed
   TLS, and Mbed TLS has no QUIC API. A second TLS stack or QUIC's hooks
   written into Mbed TLS would each be a project of its own. Go made the
   same call (HTTP/3 is not in its standard library).
4. **Client WebSocket and SSE are in** (`client.websocket`, `res:event()`):
   the server's tests need them, and the proxy middleware relays
   WebSockets.
5. **Workers inherit the supervisor's sockets** instead of
   binding with `SO_REUSEPORT` (map decision 14): the same
   distribution of connections, and reloads that drop nothing (above).
6. **Internal submodules** `@std.http.internal.*`, required only from
   `@std` code like cores: the parts are files of their own without
   becoming API (Hyrum's law).
7. **Limits stricter than the session's draft where it matters**:
   headers 64 KB in all (the draft said 1 MB: with 10,000 connections
   that is 10 GB; Node allows 16 KB, nginx 32 KB), the request target
   8 KB (414), responses read by the client 64 MiB (like
   `net`'s `read_all` and `compress`'s `max`).
8. **No OCSP stapling**: Mbed TLS does not implement it (the tls spec
   already lists OCSP under "ask first").
9. **Status names are IANA's current phrases**, one per code:
   `unprocessable_content`, `content_too_large`; 418 is not in the
   registry, so `http.error.new(418, …)` is the way.
10. **Typed getters raise a 400** for a malformed value (absent: the
    default), so a handler does not check each one; the error is an
    `http.error` caught like a returned one (the session's "400
    automatic").
11. **A handler must return a response or an error**: returning nothing
    is a 500 that names the route (a forgotten `return` is the most
    common bug of this style).
12. **`h2c` only by prior knowledge** (RFC 9113 deprecated the upgrade).
13. **Views and static files work in binaries**: `views` and
    `mw.static` take a directory (`luna run`) or an `@std.embed` file
    system (both).
14. **The CSRF middleware is Fetch Metadata first** (`Sec-Fetch-Site`
    and `Origin` checked, as Go 1.25's `CrossOriginProtection`), with
    tokens as an option for old clients.
15. **Binary size is measured at every checkpoint** with `-O size`,
    for a client-only program and a server; what pushes either past what
    it needs comes back to the user.
16. **A module per side** (the user's choice, replacing the single
    namespace of map decision 10): `@std.http` holds what both sides
    share, `@std.http.server`, `.client`, `.middleware` and `.acme` the
    rest, as `@std.compress` has a module per format. A client-only
    program carries no router, context or middleware; a server without
    ACME carries no ACME client. HTTP/1 and HTTP/2 are in both sides (Go
    does the same).
17. **Content encodings follow what the program loaded**: gzip always;
    brotli and zstd when the program required `@std.compress.brotli` or
    `.zstd` (`package.loaded`, as modules wait through `@std.async` only
    when it is loaded). The client's `Accept-Encoding` and the
    `compress` middleware offer only those, so brotli's 850 KB or so
    come only with a program that asked for them.
18. **Cookie jars are a module of their own,** `@std.http.jar` (as Go's
    `net/http/cookiejar`): a correct jar needs the Public Suffix List
    (tens of KB), which a client without cookies should not carry.

### Taken during implementation

19. llhttp's strict mode accepts a request line whose parts are separated
    by more than one space (RFC 9112 §3 allows parsing on whitespace);
    everything else of the smuggling corpus is refused. The end of a
    connection inside a head or a body is `"closed"`, never a short
    message.
20. A message without a body is one event of the parser (its head, with
    `complete`): a GET costs one call into C.
21. The client's `log` is a logger (`require("@std.log")` or
    `log.named("http")`), not `true`: the client never requires
    @std.log, so a program that does not log carries none of it.
22. Through a `socks5://` proxy (names resolved here), the address sent
    is the first IPv4 one when there is one: a proxy may have no IPv6
    route. `socks5h://` sends the name.
25. `app:group` takes middlewares only, never a function that fills it:
    Lua 5.1 cannot tell a middleware `function(c, next)` from a filler
    `function(r)` (no parameter count), and guessing would be wrong one
    time in a thousand. A group is filled through the router it returns.
24. Route constraints add a `pattern(p)` (a Lua pattern), and
    `regex(re)` needs the program to have loaded `@std.regex`: PCRE2's
    940 KB do not go into every server. `datetime(format)` is checked by
    the router itself (`%Y %m %d %H %M %S`), without `@std.datetime`'s
    zones.
23. A request on a reused connection that the server had closed while it
    was idle (closed or reset before any byte of the response) is sent
    again once on a new connection, when its body can be sent again.

26. First security review (HTTP/1 and the client), every finding fixed
    with a test: a pooled connection is reused only with the same TLS
    options; a 1xx, 204 or 304 response has no body whatever its head
    says, and nothing is kept before a head; a request on a stale
    connection goes again only when no byte of a response came and it
    is idempotent (or carries an Idempotency-Key); an upgraded
    connection, or one whose peer sent more than its response, is never
    pooled, and the parser refuses input after an upgrade; an insecure
    origin leaves Secure cookies alone (RFC 6265bis §5.7) and cookie
    limits count per site; a proxy never sees a URL's credentials, a
    proxy setting without a scheme is http and an unusable one is an
    error, never a direct connection; multipart padding and fields are
    bounded in all; a part's type cannot carry new lines; cookie
    prefixes are compared without case; attribute values over 1024
    bytes are ignored; Unix connects have a timeout.

27. `c:bind` drops the fields its schema does not declare (a table
    schema keeps its `fields` for that): a field a client adds never
    reaches the application (mass assignment), unless the schema is
    `strict` (an error) or has `rest`. Typed booleans read `true`,
    `false`, `1`, `0`, `on`, `off`, `yes`, `no`.
28. `c:format` prefers html, json, text and xml in that order when the
    client accepts several equally, then the other names alphabetically;
    `default` answers when none is acceptable (else 406), and the answer
    varies on Accept.

29. Flash messages and `with_input` live in a middleware, `mw.flash`
    (an encrypted cookie needs @std.crypto, which a server without it
    should not carry); `c:flash`, `c:old_input` and
    `redirect():with`/`with_input` raise without it. `c:xml` needs the
    program to load @std.xml (expat stays out of other servers).
    `c:set_cookie` defaults to `Path=/`.
30. Files: a weak ETag of size and mtime, Last-Modified, 304 for a
    current copy, one range (206) or several (multipart/byteranges); at
    most 16 ranges, and ranges that add up to more than the file give
    the whole file (no amplification); `If-Range` checked.

31. Workers: the supervisor binds plain sockets and passes them as
    descriptors 3, 4… (`process.spawn`'s `files`); each worker adds TLS
    itself (`tls.server`). A worker that dies is started again (with a
    growing delay when it dies at once); the reload signal starts a new
    generation, waits half a second and then drains the old one; INT and
    TERM drain every worker (`shutdown_timeout`, then KILL). `workers =
    0` is `env.cpus()`. systemd's socket activation is used when
    `LISTEN_PID` is this process and `LISTEN_FDS` matches the addresses.
    The program runs again as itself: a binary with its arguments, or
    `luna run <script>` with them.

32. `@std.http.middleware` brings @std.crypto (HMAC, AEAD, signatures
    for csrf tokens, encrypt_cookie, jwt, session ids, flash): a program
    that uses no middleware carries none of it.
33. Middlewares, as built: `cors` allows no origin until told and never
    `"*"` with credentials; `csrf` follows Fetch Metadata, then Origin,
    and lets requests without either through (not a browser), with
    tokens as an option (a cookie and a header or `_csrf` field);
    `jwt` takes the algorithm from the key, never from the token
    (`none` never; an HMAC never verified with a public key's bytes) and
    wants 32+ byte secrets; `jwt_sign` makes tokens; `session` ids are
    32 random bytes, the store a {get, set, delete} (`memory_store`,
    `file_store`; @std.sql's later), with `regenerate` for logins;
    `basic_auth` and `key_auth` compare in constant time; `mw.timeout`
    answers 503 (a cancellation passes through the server's own error
    handling to whoever cancelled).

34. Second security review (the server), every finding fixed with a
    test: `use` and `mount` prefixes compare the router's canonical
    segments (decoded, case-folded), and dot segments are resolved once
    per request ("/.." above the root is a 400); the parent's `use`
    middlewares run before a mounted app; a connection's task always
    closes, cleans up and frees its place, whatever its handler or stream
    does; TLS handshakes run in the connections' tasks (bounded by the
    header timeout and `max_connections`), not in a pool in front of
    accept; the router caps a path at 128 segments, bounds its search,
    scans multi-parameter segments linearly and takes wildcard values
    from the path; a body has one read deadline, files and large bodies
    a minimum rate (8 KB/s); `timeouts.handler` is applied (503);
    X-Forwarded-For is walked from the right without skipping an entry
    that does not parse (`ip:port` read), X-Forwarded-Proto's rightmost
    value counts; a final 1xx status raises, handler framing headers are
    dropped, a stream to HTTP/1.0 closes the connection, Expect is
    ignored for HTTP/1.0; several ranges stream from the file with a
    random boundary; `redirect():back` and `url_for` never make
    "//host"; `bind` drops undeclared fields at every depth (schemas keep
    `item` and `inner`); `send_file(path, {root})` and views never leave
    their root; integers past 15 digits are malformed; workers remove
    their variables after reading them and check the socket count; a
    descriptor is taken over once; `process.spawn` checks `files` before
    copying any.

35. Route and operation middlewares, as built: `rewrite` and `redirect`
    take `{["/old/*"] = "/new/$1"}`; paths merge repeated slashes when
    normalized (nginx's merge_slashes), so "//host" never reaches a
    Location; `trailing_slash` redirects (301 for GET/HEAD, 308 else) or
    rewrites; `method_override` turns a POST into PUT, PATCH or DELETE
    only; `metrics` labels by route pattern ("unmatched" else), never by
    raw path; `proxy` buffers the request's body, streams the answer,
    drops hop-by-hop headers (and those Connection names), retries the
    next target only when one cannot be reached, and answers 502 or 504.
    WebSocket proxying comes with WebSocket (T20).

36. Speed: a connection's wait for its next request has no timer of its
    own; one sweep per server, every quarter second, closes the
    connections past their deadline (idle, then the header timeout from
    the first byte). Hot paths read headers without method lookups and
    each app's root handler is made once. On the development machine
    (one core, the benchmark of tests/std/http_data/bench/): about 8,000
    hello-world requests per second, against about 15,000 for a raw
    @std.net echo of the same bytes; the rest is HTTP's own work (the
    parser's head, the context, routing, the response).

37. WebSocket, as built: a handshake is a route (`app:websocket`, after
    the route's middlewares); the server checks Origin (its own origin by
    default), the version (426), the key, and agrees to
    permessage-deflate only with 32 KB windows (other offers are
    declined), with or without context takeover; a compressed message is
    inflated in 1 KB pieces so a bomb stops at the message limit (1009);
    frames must be masked by clients only (1002), text must be UTF-8
    (1007), control frames short and whole; the server pings every 30 s
    and drops a peer silent for two intervals; closing is the RFC's
    handshake with a 5 s wait. `client.websocket` connects through the
    client's TLS and proxies (an HTTP proxy only by CONNECT). `mw.proxy`
    relays WebSockets both ways with the subprotocol the target chose.

38. HTTP/2, as built: nghttp2 is the core part `@std.http.native.h2`, a
    session in memory (bytes in with `feed`, bytes out with `pending`);
    `internal/h2.lua` drives it over a connection for both sides. The
    server runs one task per stream, with a reader that has the HTTP/1
    reader's interface, so the context, the middlewares and the
    responses (files, ranges, streams, SSE) are the same code over both
    protocols; the window is opened as the app reads the body, and a
    stream's writes wait while more than 256 KB is buffered. A handler
    that fails after its head is sent resets its stream (INTERNAL_ERROR),
    not the connection; shutdown sends GOAWAY and lets open streams end.
    The client keeps one connection per origin and multiplexes on it:
    one waiting task reads the connection at a time and hands the turn
    over when its own stream is done. A request body from a source is
    gathered before it is sent. `client.new({http2 = false})` keeps a
    client on HTTP/1.1, and `http2 = "h2c"` speaks HTTP/2 without TLS
    by prior knowledge, like the server's option.

39. The checkpoint's security review of WebSocket and HTTP/2, fixed:
    a stream reset before its response cancels its handler's task, and a
    connection runs at most 100 handlers (more streams are refused with
    REFUSED_STREAM): rapid reset bounded where the work is, not only in
    nghttp2. An h2 connection's idle deadline starts when its last stream
    ends and frames that open none (PING, SETTINGS) never move it; bytes
    while idle must make a request within the header timeout. A
    response's send buffer drops what was sent before it grows (a peer
    that keeps it from emptying no longer makes it hold the whole body).
    Unread request bodies go back to the connection's window, and a
    handler that ends before the body tells the client to stop
    (RST_STREAM NO_ERROR). `:authority` wins over Host; both and
    different is a malformed request. The flags that keep one writer and
    one reader per connection survive a cancelled task. WebSocket's
    silent-peer check counts only while `receive` reads (a handler that
    only sends learns from a failed send), and `close` while another task
    reads lets that task take the peer's close frame (`mw.proxy`'s relay).
    Accepted: Lua out of memory inside nghttp2's callbacks unwinds through
    C (the session is then unusable and the connection ends).

40. ACME, as built: `internal/acme.lua` speaks RFC 8555 (JWS with ES256
    over a P-256 account key, nonces kept from every answer and a
    badNonce retried, POST-as-GET, polling with Retry-After) and asks
    for ACME Renewal Information (RFC 9773), sending `replaces` with a
    renewal's order. `acme.tls(opts)` is `listen`'s `tls`: the server
    starts at once with the cached certificate or a temporary
    self-signed one, and a task obtains, caches (`cache`: the account
    key and URL, the key and chain, files 0600 in a 0700 directory) and
    renews (a random moment in the CA's window, else two thirds into the
    life; failures retried from 1 minute doubling to 6 hours and given
    to `log`), swapping the server's configuration in place.
    TLS-ALPN-01 (default) serves the challenge's certificate through
    @std.tls's `alpn_certs`; HTTP-01 runs a server of its own on
    `http_port` (80) that also redirects plain HTTP to HTTPS.
    `acme.obtain(opts)` gets a certificate for a script (HTTP-01).
    Not done: dns-01 (so no wildcards), External Account Binding,
    revocation, and several workers (`listen` refuses `workers ~= 1`
    with ACME: the CA's challenge reaches one process). The tests run
    against a CA written in the test with @std.http (it verifies every
    JWS); Mbed TLS's client cannot parse a TLS-ALPN-01 certificate (an
    unknown critical extension), so that CA accepts a handshake that
    chose acme-tls/1 and failed on that extension, and the extension's
    content is checked with `tls.certificate_info`.

41. The checkpoint's second review (the middlewares), fixed:
    `mw.proxy` writes X-Forwarded-For/-Proto/-Host itself, drops every
    forwarding header the client sent (any case, with Forwarded and
    X-Real-IP) and keeps the incoming chain only from a peer `listen`'s
    `proxy` trusts; it forwards origin-form targets without an encoded
    `/` or `\` (400 otherwise) and retries a reset only for idempotent
    methods. `redirect` and `trailing_slash` turn leading slashes into
    one and encode backslashes (`/\evil.com` was another host to
    browsers). `cache` keys by host too, honors Vary (no `Vary: *`), and
    keeps no answer to a request with Authorization or cookies unless it
    says `public`/`s-maxage`. `idempotency` scopes keys by who sent them
    (credentials, else the address; `scope`), answers 422 to the same
    key with another body, never replays Set-Cookie, and clears a key
    whose handler failed or was cancelled. The bounded stores count
    bytes (64 MB; answers over 1 MB are not kept) and compact their
    order after deletes. `limiter` keys IPv6 clients by /64. `metrics`
    labels unknown methods OTHER and caps series at 2000. `static`
    serves only files whose real path is inside its directory. Sessions
    end `max_age` (7 days) after they began, `file_store` removes
    expired files hourly, `memory_store` evicts in constant time; flash
    values expire after `max_age` (600 s). Accepted: zstd decoders keep
    a 128 MiB window (pages are touched only as output is produced, and
    output is bounded by the body limit).

42. The final checkpoint (2026-10-13):
    - Every suite (`all`, with cross under qemu) and `xmake bootstrap`
      (gen 2 == gen 3, the `quick` suites with gen 3) pass.
    - Interop (tests/std/http_data/interop/interop.sh, Alpine): curl
      over HTTP/1.1, h2 (TLS, ALPN), h2c by prior knowledge, POST, a
      1 MiB body, 20 parallel requests and gzip all pass. h2spec 2.6:
      138 of 146; the 8 others are nghttp2 1.70's behavior with RFC
      7540 priorities off (frames on closed streams and PRIORITY frames
      ignored, a stream's window overflow answered with GOAWAY instead
      of RST_STREAM, a lower stream id seen after a response was
      already sent): none lets a peer do more than RFC 9113 allows.
      Autobahn's fuzzing client: 247 cases without compression OK (4
      non-strict, 3 informational), 162 of permessage-deflate's OK and
      54 unimplemented (window sizes other than 32 KB, declined by
      design, decision 37), none failed. Pebble was not run.
    - Sizes with `-O size`: a client-only program 2.0 MB, a server
      2.2 MB (Mbed TLS, nghttp2, llhttp and the compressors they may
      use), a program that only uses `@std.http` 254 KB.
    - Speed (tests/std/http_data/bench/bench.sh: each server in a
      container with one CPU and 256 MB, wrk with 50 connections on
      other CPUs): about 8,000 hello-world requests per second for
      @std.http against about 30,000 for Go's net/http, with 8 MB and
      6 MB of memory. The goal of 10,000 is not reached: the rest is the
      interpreter (Lua 5.1, no JIT) running the parser's head, the
      context, the router and the response for each request.

Application options that were accepted and not read (2026-11-03):

43. `stream_request_body`, as built. The body was never read before the
    handler (HTTP/1.1 pulls it from the connection and HTTP/2 from the
    stream, whose window opens as pieces are taken), so the option does
    not change when bytes are read: it lets a handler take them in
    pieces. `c:body_reader()` (idempotent) returns `read(n)` (at most `n`
    bytes, default 64 KiB, waiting for at least one; `nil` at the end) and
    `chunks()` (an iterator of the arrival's pieces; called by hand inside
    a task, as the client's); both share what a `read` left over. Without
    the option it raises, like `c:flash` without `mw.flash`; after
    `c:body()`, `c:form()` or `c:bind()` it raises too (a body is read once,
    whole or in pieces), and those raise after it. One pull function
    serves `c:body()` and the reader, so the limits are the same code:
    `Content-Length` over the limit is a 413 when the reader is made,
    what arrives past it (chunked, decompressed by `mw.decompress`) a
    413 after the pieces before it were given, `mw.body_limit` lowers it,
    errors are the HTTP errors `c:body()` raises (413, 408, 400) and a
    failed reader raises the same error again. `Expect: 100-continue` is
    answered at the first read. The wait for the peer is not one
    deadline for the whole body (a long upload would never fit it): its
    budget is the read timeout plus the time a peer sending 8 KiB/s needs
    for what arrived, and only the time spent waiting counts, not the
    handler's work between reads, so a trickling client is a 408 and a slow
    handler is not. The listener's `limits.body_bytes` (4 MiB) still
    bounds the total: bigger uploads raise it. `c:body()` keeps its
    single deadline. `app:test` streams too (its request is one piece
    from the in-memory connection). Over HTTP/2 a slow handler holds the
    sender back through the flow-control window; the limit's 413 leaves the
    connection and its other streams alone.
44. `secret` is removed from the application's options (it was accepted
    and never read). The keys already have owners: `mw.flash` (and so
    `redirect():with`, `with_input`), `mw.encrypt_cookie`, `mw.jwt` and the
    `session` stores take their own `secret` or `key`, with checks of
    their length, and the middlewares are where @std.crypto comes in
    (decisions 29 and 32): an application-wide secret would have to be
    read by each of them, tie the app to the crypto module a plain server
    does not carry, and share one key between uses (flash and encrypted
    cookies seal with the same AEAD) that should not share it. The
    sessions keep ids, not signed cookies, so they need no key at all.
    One place per key; an option that would look like it encrypts and does
    not is the worst case, so `server.app({secret = …})` now raises
    "unknown option 'secret'".
45. `server_header` and `name`: with `server_header = true` every answer of
    the application carries `Server: <name>` (`"luna"` when the app has no
    name), unless the handler or a middleware set a `Server` of its own;
    without it, no `Server` header at all (the default).
    It is the application's answer, so it also covers 404, 405, errors,
    the 421 of virtual hosts and `app:test`, over HTTP/1.1 and HTTP/2; the
    bare refusals that never reach the application (414, 431, a
    malformed request) have none. `name` is validated (a text without
    control characters: it goes into a header).
46. `methods`: the request method is checked after the host is chosen and
    before any middleware (including `pre`), so a refused method is nobody's
    business but the server's: 501 Not Implemented (RFC 9110 §15.6.2),
    answered like any HTTP error (JSON or text) and counted by no
    logger. A list is the whole set (upper-case tokens, as `app:add`'s):
    `{"GET", "POST"}` refuses HEAD and OPTIONS too, so a list names them if
    wanted. `nil` is GET, HEAD, POST, PUT, PATCH, DELETE, CONNECT and
    OPTIONS (the registry's, TRACE out: an echo of the request, which
    leaks what proxies add to it) plus any method a route was added for
    with `app:add` (also in groups and in apps mounted under it), so
    WebDAV-style methods work without a list; `app:all` covers the
    standard ones only. llhttp still answers 400 to a method that is no
    token. The method of a mounted app is checked by the application
    that was reached first (a host's, then the parent).

## Open questions

- The exact versions are confirmed when each part starts (llhttp,
  nghttp2, the Public Suffix List snapshot).
