---
title: Servi una directory di file
order: 50
---

# Servi una directory di file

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

`mw.static` risponde alle richieste di file di una directory con il loro contenuto. `app:test` fa passare ogni richiesta attraverso lo stesso codice di una connessione reale, quindi la ricetta verifica le risposte senza aprire una porta.
