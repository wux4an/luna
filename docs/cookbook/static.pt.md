---
title: Servir uma pasta de arquivos
order: 50
---

# Servir uma pasta de arquivos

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

`mw.static` responde aos pedidos de arquivos de uma pasta com o conteúdo deles. `app:test` passa cada pedido pelo mesmo código de uma conexão real, então a receita verifica as respostas sem abrir uma porta.
