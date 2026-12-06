---
title: Un acortador d'enllaços
order: 20
---

# Un acortador d'enllaços

Al final tindràs un servidor web. Converteix una adreça llarga en un codi curt, redirigeix `/code` cap a l'adreça llarga i compta les visites. Les seves proves s'executen sense xarxa. També el compiles per a un servidor arm64.

El servidor fa servir [`@std.http`] per a les seves rutes i respostes, [`@std.sql`] per a la base de dades i [`@std.random`] per als codis. No escrius SQL.

## Crea el projecte

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Declara la taula

La taula d'enllaços és una declaració. [`@std.sql`] la crea a la base de dades, i comprova cada valor que insereixes.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Una fila per enllaç curt. `code` és la part després del host: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` fa que la base de dades rebutgi una segona fila amb el mateix codi. `sql.now` omple l'hora de cada fila que insereixes.

## Escriu les rutes

L'aplicació és una funció de la base de dades. `app:post` i `app:get` prenen un camí i una funció que retorna la resposta. La funció rep la petició com a `c`. `c:json_body()` llegeix el cos com a JSON, i `c:param("code")` llegeix la part `:code` del camí. `c:status(201):json(...)` respon amb un codi d'estat i un cos JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- Els caràcters d'un codi: ni 0, ni 1, ni l, que s'assemblen a altres caràcters.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Un codi de sis caràcters del generador aleatori del sistema.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- L'aplicació sobre la base de dades `db` (una connexió oberta de @std.sql).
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

`db:update(..., {["hits +"] = 1})` suma un a la columna de la base de dades, de manera que dues visites alhora mai no perden un recompte. Una petició amb un codi desconegut respon 404.

## Inicia el servidor

El punt d'entrada obre la base de dades, crea la taula i escolta al port 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` crea la taula si falta, i la canvia quan canvia la declaració. El fitxer `shortener.db` apareix al directori on s'inicia el servidor.

## Prova sense xarxa

`app:test` envia una petició per les mateixes rutes i retorna la resposta. Les proves fan servir una base de dades en memòria, de manera que cada prova comença buida:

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

## Executa el servidor

Compila el programa per a aquesta màquina, i després inicia'l:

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

L'informe també llista els mòduls que inclou el binari, tal com ho fa l'informe de l'[ordre todo](todo.md). El servidor no imprimeix res. En un altre terminal, crea un enllaç:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Segueix el codi. El servidor respon amb una redirecció cap a l'adreça llarga:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Llegeix les estadístiques de l'enllaç. La redirecció ha comptat una visita:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

El servidor no té inici de sessió. Qualsevol que arribi al port 8080 pot crear enllaços, de manera que posa'l darrere d'un proxy o d'un tallafocs abans de publicar-lo.

## Compila per a un servidor arm64

Compila el mateix programa per a `linux/arm64`, i dona al binari el seu propi nom:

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

La primera compilació per a un objectiu és lenta. Aquest programa va trigar uns sis minuts aquí, perquè Luna compila cada mòdul estàndard que fa servir per a aquell objectiu. Luna guarda els mòduls compilats a la seva memòria cau, de manera que les compilacions posteriors són més ràpides. Aquest programa encara triga desenes de segons, perquè fa servir molts mòduls. Copia `dist/shortener-arm64` a un servidor Linux arm64 per executar-lo.

Següent: [Un resum de registres](digest.md).
