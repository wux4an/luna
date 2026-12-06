---
title: Un accorciatore di link
order: 20
---

# Un accorciatore di link

Alla fine avrai un server web. Trasforma un indirizzo lungo in un codice breve, reindirizza `/codice` all'indirizzo lungo e conta le visite. I suoi test girano senza rete. Compili anche il programma per un server arm64.

Il server usa [`@std.http`] per le sue rotte e le sue risposte, [`@std.sql`] per il database e [`@std.random`] per i codici. Non scrivi SQL.

## Crea il progetto

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Dichiara la tabella

La tabella dei link è una dichiarazione. [`@std.sql`] la crea nel database, e controlla ogni valore che inserisci.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Una riga per ogni link breve. `code` è la parte dopo l'host: /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` fa sì che il database rifiuti una seconda riga con lo stesso codice. `sql.now` riempie l'ora di ogni riga che inserisci.

## Scrivi le rotte

L'applicazione è una funzione del database. `app:post` e `app:get` ricevono un percorso e una funzione che restituisce la risposta. La funzione riceve la richiesta come `c`. `c:json_body()` legge il corpo come JSON, e `c:param("code")` legge la parte `:code` del percorso. `c:status(201):json(...)` risponde con un codice di stato e un corpo JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- I caratteri di un codice: niente 0, 1 o l, che somigliano ad altri caratteri.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Un codice di sei caratteri dal generatore casuale del sistema.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- L'applicazione sul database `db` (una connessione @std.sql aperta).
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

`db:update(..., {["hits +"] = 1})` aggiunge uno alla colonna nel database, quindi due visite contemporanee non perdono mai un conteggio. Una richiesta per un codice sconosciuto risponde 404.

## Avvia il server

Il punto di ingresso apre il database, crea la tabella e resta in ascolto sulla porta 8080:

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` crea la tabella se manca, e la modifica quando cambia la dichiarazione. Il file `shortener.db` compare nella directory dove parte il server.

## Testa senza rete

`app:test` invia una richiesta attraverso le stesse rotte e restituisce la risposta. I test usano un database in memoria, quindi ogni test parte vuoto:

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

## Esegui il server

Compila il programma per questa macchina, poi avvialo:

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

Il report elenca anche i moduli che il binario include, come fa il report del [comando todo](todo.md). Il server non stampa nulla. In un altro terminale, crea un link:

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Segui il codice. Il server risponde con un reindirizzamento all'indirizzo lungo:

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Leggi le statistiche del link. Il reindirizzamento ha contato una visita:

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

Il server non ha un login. Chiunque raggiunga la porta 8080 può creare link, quindi mettilo dietro un proxy o un firewall prima di pubblicarlo.

## Compila per un server arm64

Compila lo stesso programma per `linux/arm64`, e dai al binario un nome proprio:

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

La prima compilazione per un target è lenta. Questo programma qui ha richiesto circa sei minuti, perché Luna compila per quel target ogni modulo standard che usa. Luna conserva i moduli compilati nella sua cache, quindi le compilazioni successive sono più veloci. Questo programma richiede comunque decine di secondi, perché usa molti moduli. Copia `dist/shortener-arm64` su un server Linux arm64 per eseguirlo.

Avanti: [Un riepilogo di log](digest.md).
