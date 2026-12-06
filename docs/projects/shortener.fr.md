---
title: Un raccourcisseur de liens
order: 20
---

# Un raccourcisseur de liens

À la fin, vous avez un serveur web. Il transforme une longue adresse en un court code, redirige `/code` vers la longue adresse et compte les visites. Ses tests tournent sans réseau. Vous le compilez aussi pour un serveur arm64.

Le serveur utilise [`@std.http`] pour ses routes et ses réponses, [`@std.sql`] pour la base de données et [`@std.random`] pour les codes. Vous n'écrivez aucun SQL.

## Créer le projet

```sh
luna init shortener
cd shortener
rm src/greet.lua tests/greet_test.lua
```

## Déclarer la table

La table des liens est une déclaration. [`@std.sql`] la crée dans la base de données, et vérifie chaque valeur que vous insérez.

```lua no-run
-- src/links.lua
local sql = require("@std.sql")

-- Une ligne par lien court. `code` est la partie après l'hôte : /abc123.
return sql.table("links", {
  id = sql.id(),
  code = sql.text{unique = true},
  url = sql.text(),
  hits = sql.integer{default = 0},
  created_at = sql.time{default = sql.now},
})
```

`sql.text{unique = true}` fait refuser à la base de données une deuxième ligne avec le même code. `sql.now` remplit l'heure de chaque ligne que vous insérez.

## Écrire les routes

L'application est une fonction de la base de données. `app:post` et `app:get` prennent un chemin et une fonction qui renvoie la réponse. La fonction reçoit la requête sous le nom `c`. `c:json_body()` lit le corps comme du JSON, et `c:param("code")` lit la partie `:code` du chemin. `c:status(201):json(...)` répond avec un code de statut et un corps JSON.

```lua no-run
-- src/app.lua
local http = require("@std.http")
local server = require("@std.http.server")
local random = require("@std.random")
local links = require("links")

-- Les caractères d'un code : ni 0, ni 1, ni l, qui ressemblent à d'autres caractères.
local ALPHABET = {}
for c in ("abcdefghijkmnopqrstuvwxyz23456789"):gmatch(".") do
  ALPHABET[#ALPHABET + 1] = c
end

-- Un code de six caractères issu du générateur aléatoire du système.
local function new_code()
  local chars = {}
  for i = 1, 6 do
    chars[i] = random.secure:choice(ALPHABET)
  end
  return table.concat(chars)
end

local M = {}

-- L'application au-dessus de la base `db` (une connexion @std.sql ouverte).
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

`db:update(..., {["hits +"] = 1})` ajoute un à la colonne dans la base de données, donc deux visites en même temps ne perdent jamais un compte. Une requête pour un code inconnu répond 404.

## Démarrer le serveur

Le point d'entrée ouvre la base de données, crée la table, et écoute sur le port 8080 :

```lua no-run
-- src/main.lua
local sql = require("@std.sql")
local app = require("app")
local links = require("links")

local db = assert(sql.open("sqlite:shortener.db", {schema = {links}}))
assert(db:sync())
assert(app.new(db):listen(":8080"))
```

`db:sync()` crée la table si elle manque, et la modifie quand la déclaration change. Le fichier `shortener.db` apparaît dans le dossier où démarre le serveur.

## Tester sans réseau

`app:test` envoie une requête par les mêmes routes et renvoie la réponse. Les tests utilisent une base de données en mémoire, donc chaque test démarre vide :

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

## Lancer le serveur

Compilez le programme pour cette machine, puis démarrez-le :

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

Le rapport liste aussi les modules que le binaire inclut, comme le fait le rapport de la [commande todo](todo.md). Le serveur n'affiche rien. Dans un autre terminal, créez un lien :

```sh
curl -s -X POST -H 'Content-Type: application/json' -d '{"url":"https://example.com/docs"}' localhost:8080/links
```

```text
{"url":"https://example.com/docs","code":"6hz925"}
```

Suivez le code. Le serveur répond par une redirection vers la longue adresse :

```sh
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' localhost:8080/6hz925
```

```text
302 https://example.com/docs
```

Lisez les statistiques du lien. La redirection a compté une visite :

```sh
curl -s localhost:8080/links/6hz925
```

```text
{"url":"https://example.com/docs","hits":1,"code":"6hz925"}
```

Le serveur n'a pas de connexion. Toute personne qui atteint le port 8080 peut créer des liens. Placez-le donc derrière un proxy ou un pare-feu avant de le publier.

## Compiler pour un serveur arm64

Compilez le même programme pour `linux/arm64`, et donnez au binaire son propre nom :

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

La première construction pour une cible est lente. Ce programme a pris environ six minutes ici, car Luna compile pour cette cible chaque module standard qu'il utilise. Luna garde les modules compilés dans son cache, donc les constructions suivantes sont plus rapides. Ce programme prend encore des dizaines de secondes, car il utilise beaucoup de modules. Copiez `dist/shortener-arm64` sur un serveur Linux arm64 pour le lancer.

Suite : [Un résumé de journal](digest.md).
