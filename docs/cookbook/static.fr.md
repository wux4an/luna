---
title: Servir un dossier de fichiers
order: 50
---

# Servir un dossier de fichiers

```lua
local fs = require("@std.fs")
local mw = require("@std.http.middleware")
local server = require("@std.http.server")

assert(fs.write("public/index.html", "<h1>Welcome</h1>", { parents = true }))

local app = server.app()
app:use(mw.static("public"))

local page = app:test({ method = "GET", path = "/index.html" })
print(page.status, page:text())
print(app:test({ method = "GET", path = "/nope.html" }).status)
```

```text
200	<h1>Welcome</h1>
404
```

`mw.static` répond aux requêtes de fichiers d'un dossier avec leur contenu. `app:test` fait passer chaque requête par le même code qu'une vraie connexion, donc la recette vérifie les réponses sans ouvrir de port.
