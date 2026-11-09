---
title: Servește un director de fișiere
order: 50
---

# Servește un director de fișiere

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

`mw.static` răspunde cererilor pentru fișiere dintr-un director cu conținutul lor. `app:test` trece fiecare cerere prin același cod ca o conexiune reală, deci rețeta verifică răspunsurile fără să deschidă un port.
