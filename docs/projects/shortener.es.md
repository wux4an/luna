---
title: Un acortador de enlaces
order: 20
---

# Un acortador de enlaces

Al final tendrás un servidor web. Convierte una dirección larga en un código corto, redirige `/código` a la dirección larga y cuenta las visitas. Sus pruebas funcionan sin red. También lo compilas para un servidor arm64.

El servidor usa [`@std.http`] para sus rutas y respuestas, [`@std.sql`] para la base de datos y [`@std.random`] para los códigos. No escribes SQL.

## Crea el proyecto

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Declara la tabla

La tabla de enlaces es una declaración. [`@std.sql`] la crea en la base de datos, y comprueba cada valor que insertas.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Una fila por enlace corto. `code` es la parte después del host: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` hace que la base de datos rechace una segunda fila con el mismo código. `sql.now` rellena la hora de cada fila que insertas.

## Escribe las rutas

La aplicación es una función de la base de datos. `app:post` y `app:get` reciben una ruta y una función que devuelve la respuesta. La función recibe la petición como `c`. `c:json_body()` lee el cuerpo como JSON, y `c:param("code")` lee la parte `:code` de la ruta. `c:status(201):json(...)` responde con un código de estado y un cuerpo JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- Los caracteres de un código: nada de 0, 1 ni l, que se parecen a otros caracteres.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Un código de seis caracteres del generador aleatorio del sistema.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- La aplicación sobre la base de datos `db` (una conexión abierta de @std.sql).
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

`db:update(..., {["hits +"] = 1})` suma uno a la columna en la base de datos, así que dos visitas al mismo tiempo nunca pierden una cuenta. Una petición con un código desconocido responde 404.

## Inicia el servidor

El punto de entrada abre la base de datos, crea la tabla y escucha en el puerto 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` crea la tabla si falta, y la cambia cuando cambia la declaración. El archivo `shortener.db` aparece en el directorio desde el que arranca el servidor.

## Prueba sin red

`app:test` envía una petición por las mismas rutas y devuelve la respuesta. Las pruebas usan una base de datos en memoria, así que cada prueba empieza vacía:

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

## Arranca el servidor

Compila el programa para esta máquina, y luego inícialo:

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

El informe también enumera los módulos que incluye el binario, como hace el informe del [comando de tareas pendientes](todo.md). El servidor no imprime nada. En otra terminal, crea un enlace:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Sigue el código. El servidor responde con una redirección a la dirección larga:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Lee las estadísticas del enlace. La redirección contó una visita:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

El servidor no tiene inicio de sesión. Cualquiera que llegue al puerto 8080 puede crear enlaces, así que ponlo detrás de un proxy o de un cortafuegos antes de publicarlo.

## Compila para un servidor arm64

Compila el mismo programa para `linux/arm64`, y dale al binario su propio nombre:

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

La primera compilación para un target es lenta. Este programa tardó unos seis minutos aquí, porque luna compila para ese target cada módulo estándar que usa. Luna guarda los módulos compilados en su caché, así que las compilaciones posteriores son más rápidas. Aun así, este programa tarda decenas de segundos, porque usa muchos módulos. Copia `dist/shortener-arm64` a un servidor Linux arm64 para ejecutarlo.

Siguiente: [Un resumen de registros](digest.md).
