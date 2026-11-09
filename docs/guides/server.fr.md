---
title: Servir du HTTP
order: 150
---

# Servir du HTTP

[`@std.http.server`] construit une application web : des routes qui associent une méthode et un chemin, les gestionnaires qui y répondent, et des middlewares qui s'exécutent avant ou après chaque requête. Ce guide construit une petite application, la teste sans réseau, puis la sert.

## Ajouter une route

Créez l'application avec `server.app()`. Chaque route est une méthode, comme `app:get`, un chemin et un gestionnaire. Un segment de chemin qui commence par `:` est un paramètre, et le gestionnaire le lit avec `c:param` :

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

Le gestionnaire renvoie la réponse. `c:text` répond avec du texte, `c:html` avec du HTML et `c:json` avec du JSON.

## Lire du JSON dans une requête

`c:json_body` décode le corps d'une requête en JSON. Réglez le statut de la réponse avec `c:status` avant de répondre :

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

## Lire un gros corps au fil de l'arrivée

`c:body` lit tout le corps avant de rendre la main, ce qui convient à un formulaire ou à un document JSON. Un envoi de fichier que vous voulez vérifier, compter ou écrire sur le disque morceau par morceau a besoin de `stream_request_body = true` dans les options de l'application. Alors `c:body_reader` vous donne `read(n)`, qui renvoie jusqu'à `n` octets au fur et à mesure de leur arrivée, et `nil` à la fin :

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

Les limites restent en vigueur pendant le flux. Le serveur répond `413` quand le corps dépasse le `body_limit` de l'application (4 MiB par défaut ; augmentez `limits.body_bytes` dans `listen` pour des envois plus gros), et `408` quand le client cesse d'envoyer. Un corps ne se lit qu'une fois : après `c:body_reader`, `c:body`, `c:form` et `c:bind` lèvent une erreur.

## Choisir les méthodes et l'en-tête Server

Une application accepte les méthodes standard (sauf `TRACE`) et répond `501` à toute autre. Passez `methods` pour en accepter moins : la liste est l'ensemble complet, donc elle nomme `HEAD` et `OPTIONS` si vous les voulez. L'en-tête `Server` est désactivé par défaut ; `server_header = true` envoie le `name` de l'application :

```lua
local server = require("@std.http.server")
local app = server.app({ name = "notes", server_header = true, methods = { "GET", "HEAD", "OPTIONS" } })
app:get("/", function(c) return c:text("ok") end)

app:test({ method = "GET", path = "/" }).headers.server --> "notes"
app:test({ method = "DELETE", path = "/" }).status --> 501
```

## Lire les valeurs de la requête

`c:query` lit une valeur de la chaîne de requête, et `c:query_int` la lit comme un entier. Une valeur par défaut s'applique quand la valeur manque :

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

## Servir les fichiers d'un dossier

`mw.static` répond aux requêtes de fichiers d'un dossier. C'est un middleware, donc ajoutez-le avec `app:use`. Son premier argument est le dossier :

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

## Ajouter un middleware

Un middleware s'exécute avant chaque route et peut modifier la requête ou la réponse. `mw.logger` écrit une ligne pour chaque requête, et `mw.request_id` ajoute un identifiant à chaque réponse. Cet exemple garde les lignes de journal dans une table au lieu de les écrire :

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

## Répondre aux erreurs

Un gestionnaire qui lève une erreur reçoit la réponse `500`, et le serveur continue de tourner. Le serveur écrit la méthode, le chemin et l'erreur sur stderr. Une route qui n'existe pas reçoit `404` :

```lua
local server = require("@std.http.server")
local app = server.app()
app:get("/boom", function() error("broken") end)

app:test({ method = "GET", path = "/boom" }).status --> 500
app:test({ method = "GET", path = "/nope" }).status --> 404
```

## Écouter sur un port

`app:listen` démarre le serveur et attend les requêtes. Il ne rend pas la main tant que le programme tourne. Utilisez un port libre sur la machine, et une adresse que vous pouvez joindre, comme `127.0.0.1` :

```lua no-run
local server = require("@std.http.server")
local app = server.app()

app:get("/", function(c) return c:text("ok") end)
assert(app:listen("127.0.0.1:8080"))
```

Ouvrez `http://127.0.0.1:8080/` dans un navigateur, ou lancez `curl` dessus. Arrêtez le programme avec `Ctrl-C`.

## Ce qui peut mal tourner

- Un port déjà utilisé par un autre programme fait échouer `listen`. Choisissez un autre port, ou arrêtez le programme qui l'utilise.
- Une application n'a pas de secret propre. Un middleware qui en a besoin, comme `mw.flash` ou `mw.encrypt_cookie`, le reçoit dans ses propres options.
- Un corps de requête qui n'est pas du JSON fait lever une erreur à `c:json_body`. Le serveur répond `400` avec un message qui indique que le corps n'est pas du JSON. Vérifiez le corps avec [`@std.schema`] avant de l'utiliser.

## Voir aussi

- [Appeler une API HTTP](client.md) : l'autre côté des mêmes requêtes.
- [Utiliser une base de données](database.md) : stocker ce que les gestionnaires renvoient.
