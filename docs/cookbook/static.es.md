---
title: Sirve un directorio de archivos
order: 50
---

# Sirve un directorio de archivos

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

`mw.static` responde a las peticiones de archivos de un directorio con su contenido. `app:test` ejecuta cada petición por el mismo código que una conexión real, así que la receta comprueba las respuestas sin abrir un puerto.
