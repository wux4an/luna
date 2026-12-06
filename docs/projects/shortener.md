---
title: A link shortener
order: 20
---

# A link shortener

By the end you have a web server. It turns a long address into a short code, redirects `/code` to the long address and counts the visits. Its tests run without a network. You also build it for an arm64 server.

The server uses [`@std.http`] for its routes and responses, [`@std.sql`] for the database and [`@std.random`] for the codes. You write no SQL.

## Create the project

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Declare the table

The table of links is a declaration. [`@std.sql`] creates it in the database, and checks every value you insert.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- One row per short link. `code` is the part after the host: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` makes the database refuse a second row with the same code. `sql.now` fills in the time of each row you insert.

## Write the routes

The application is a function of the database. `app:post` and `app:get` take a path and a function that returns the response. The function receives the request as `c`. `c:json_body()` reads the body as JSON, and `c:param("code")` reads the `:code` part of the path. `c:status(201):json(...)` answers with a status code and a JSON body.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- The characters of a code: no 0, 1 or l, which look like other characters.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- A code of six characters from the system's random generator.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- The application over the database `db` (an open @std.sql connection).
function M.new(db)
  local app = server.app()

  app:post("/links", function(c)
    local body = c:json_body()
    if type(body) ~= "table" or type(body.url) ~= "string" or not body.url:match("^https?://") then
      return c:status(422):json({error = "url must start with http:// or https://"})
    end
    local row = assert(db:insert(links, {code = new_code(), url = body.url}))
    return c:status(201):json({code = row.code, url = row.url})
  end)

  app:get("/:code", function(c)
    local row = db:first(links:where{code = c:param("code")})
    if not row then
      return c:status(404):json({error = "no such link"})
    end
    assert(db:update(links:where{id = row.id}, {["hits +"] = 1}))
    return c:redirect(row.url, http.status.found)
  end)

  app:get("/links/:code", function(c)
    local row = db:first(links:where{code = c:param("code")})
    if not row then
      return c:status(404):json({error = "no such link"})
    end
    return c:json({code = row.code, url = row.url, hits = row.hits})
  end)

  return app
end

return M
```

`db:update(..., {["hits +"] = 1})` adds one to the column in the database, so two visits at once never lose a count. A request for an unknown code answers 404.

## Start the server

The entry point opens the database, creates the table, and listens on port 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` creates the table if it is missing, and changes it when the declaration changes. The file `shortener.db` appears in the folder where the server starts.

## Test without a network

`app:test` sends a request through the same routes and returns the response. The tests use an in-memory database, so each test starts empty:

```lua no-run
-- tests/app_test.lua
local test = require("@std.test")
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

test.describe("shortener", function()
  local db

  test.before_each(function()
    db = assert(sql.open("sqlite::memory:", {schema = {links}}))
    assert(db:sync())
  end)

  test("creates a short link", function()
    local res = app.new(db):test({method = "POST", path = "/links", json = {url = "https://example.com/a"}})
    test.eq(res.status, 201)
    test.eq(#res:json().code, 6)
  end)

  test("redirects and counts the hit", function()
    local server = app.new(db)
    local code = server:test({method = "POST", path = "/links", json = {url = "https://example.com/a"}}):json().code
    local res = server:test({method = "GET", path = "/" .. code})
    test.eq(res.status, 302)
    test.eq(res.headers.location, "https://example.com/a")
    test.eq(server:test({method = "GET", path = "/links/" .. code}):json().hits, 1)
  end)

  test("refuses a url that is not http", function()
    local res = app.new(db):test({method = "POST", path = "/links", json = {url = "ftp://example.com"}})
    test.eq(res.status, 422)
  end)

  test("unknown codes are 404", function()
    test.eq(app.new(db):test({method = "GET", path = "/nope42"}).status, 404)
  end)
end)
```

```sh
luna test
```

```text
tests/app_test.lua (0.08 s)
  ✓ shortener > creates a short link
  ✓ shortener > redirects and counts the hit
  ✓ shortener > refuses a url that is not http
  ✓ shortener > unknown codes are 404

4 test(s) in 1 file(s): 4 passed, 0 failed (0.1 s)
```

## Run the server

Build the program for this machine, then start it:

```sh
luna build
./dist/shortener
```

```text
☾ luna build  shortener 0.1.0 · speed · linux/amd64
  ✓ resolve
  ✓ compile     3 objects
  ✓ link        4.4 MB
● built shortener 0.1.0 in 67.2 s
  dist/shortener   4.4 MB
```

The report also lists the modules the binary includes, as the [todo command](todo.md) report does. The server prints nothing. In another terminal, create a link:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Follow the code. The server answers with a redirect to the long address:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Read the link's statistics. The redirect counted one hit:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

The server has no login. Anyone who reaches port 8080 can create links, so put it behind a proxy or a firewall before you publish it.

## Build for an arm64 server

Build the same program for `linux/arm64`, and give the binary its own name:

```sh
luna build -t linux/arm64 -o dist/shortener-arm64
```

```text
☾ luna build  shortener 0.1.0 · speed · linux/arm64
  ✓ resolve
  ✓ compile     3 objects
  ✓ link        4.3 MB
● built shortener 0.1.0 in 357.7 s
  dist/shortener-arm64   4.3 MB
```

The first build for a target is slow. This program took about six minutes here, because Luna compiles every standard module it uses for that target. Luna keeps the compiled modules in its cache, so later builds are faster. This program still takes tens of seconds, because it uses many modules. Copy `dist/shortener-arm64` to an arm64 Linux server to run it.

Next: [A log digest](digest.md).
