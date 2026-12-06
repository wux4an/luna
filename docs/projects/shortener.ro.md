---
title: Un scurtător de linkuri
order: 20
---

# Un scurtător de linkuri

Până la final vei avea un server web. Transformă o adresă lungă într-un cod scurt, redirecționează `/cod` către adresa lungă și numără vizitele. Testele lui rulează fără rețea. Îl compilezi și pentru un server arm64.

Serverul folosește [`@std.http`] pentru rute și răspunsuri, [`@std.sql`] pentru baza de date și [`@std.random`] pentru coduri. Nu scrii SQL.

## Creează proiectul

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Declară tabelul

Tabelul de linkuri este o declarație. [`@std.sql`] îl creează în baza de date și verifică fiecare valoare pe care o inserezi.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Un rând pentru fiecare link scurt. `code` este partea de după gazdă: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` face ca baza de date să refuze un al doilea rând cu același cod. `sql.now` completează ora fiecărui rând pe care îl inserezi.

## Scrie rutele

Aplicația este o funcție a bazei de date. `app:post` și `app:get` primesc o cale și o funcție care returnează răspunsul. Funcția primește cererea ca `c`. `c:json_body()` citește corpul ca JSON, iar `c:param("code")` citește partea `:code` din cale. `c:status(201):json(...)` răspunde cu un cod de stare și un corp JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- Caracterele unui cod: fără 0, 1 sau l, care arată ca alte caractere.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Un cod de șase caractere, din generatorul de numere aleatoare al sistemului.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- Aplicația peste baza de date `db` (o conexiune @std.sql deschisă).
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

`db:update(..., {["hits +"] = 1})` adună unu la coloana din baza de date, deci două vizite simultane nu pierd niciodată o numărătoare. O cerere pentru un cod necunoscut răspunde 404.

## Pornește serverul

Punctul de intrare deschide baza de date, creează tabelul și ascultă pe portul 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` creează tabelul dacă lipsește și îl schimbă când se schimbă declarația. Fișierul `shortener.db` apare în directorul din care pornește serverul.

## Testează fără rețea

`app:test` trimite o cerere prin aceleași rute și returnează răspunsul. Testele folosesc o bază de date în memorie, deci fiecare test începe gol:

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

## Rulează serverul

Compilează programul pentru această mașină, apoi pornește-l:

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

Raportul listează și modulele pe care le include binarul, ca raportul comenzii [todo](todo.md). Serverul nu afișează nimic. Dintr-un alt terminal, creează un link:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Urmează codul. Serverul răspunde cu o redirecționare către adresa lungă:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Citește statisticile linkului. Redirecționarea a numărat o vizită:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

Serverul nu are autentificare. Oricine ajunge la portul 8080 poate crea linkuri, deci pune-l în spatele unui proxy sau al unui firewall înainte să îl publici.

## Compilează pentru un server arm64

Compilează același program pentru `linux/arm64` și dă binarului propriul nume:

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

Prima compilare pentru o țintă este lentă. Acest program a durat aici aproximativ șase minute, pentru că luna compilează fiecare modul standard pe care îl folosește pentru acea țintă. Luna păstrează modulele compilate în cache, deci compilările ulterioare sunt mai rapide. Programul tot durează zeci de secunde, pentru că folosește multe module. Copiază `dist/shortener-arm64` pe un server Linux arm64 ca să îl rulezi.

Urmează: [Un rezumat al jurnalului](digest.md).
