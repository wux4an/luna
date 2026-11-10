---
title: Serveix un directori de fitxers
order: 50
---

# Serveix un directori de fitxers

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

`mw.static` respon les peticions de fitxers d'un directori amb el seu contingut. `app:test` executa cada petició pel mateix codi que una connexió real, de manera que la recepta comprova les respostes sense obrir cap port.
