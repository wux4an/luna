---
title: luna
order: 0
---

# luna

Luna este un runtime și un toolchain Lua 5.1 într-un singur executabil static. `luna run` rulează un script Lua. `luna build` transformă același script într-un binar independent, fără runtime sau bibliotecă partajată de instalat.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Compilează scriptul într-un singur fișier, apoi rulează acel fișier pe orice mașină x86_64 Linux:

```sh
luna build hello.lua -o hello
./hello
```

Cere serverului un salut dintr-un alt terminal:

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

Binarul conține mașina virtuală Lua și doar modulele standard pe care le folosește programul. Executabilul `luna` conține și un compilator C și C++, deci `luna cc` și `luna c++` compilez și aceste programe.

## Patru moduri de a începe

- **Prima dată cu Lua?** Citește [Începe aici](start/index.md), apoi [Un tur al Lua](tour/index.md).
- **Cunoști Lua?** Citește [Concepte](concepts/index.md), apoi [Construiește un program real](projects/index.md).
- **Ai nevoie de un răspuns acum?** Caută în [Ghidurile practice](guides/index.md), în [cartea de rețete](cookbook/index.md) sau în [biblioteca standard](std/index.md).
- **Evaluezi luna?** Citește [luna și alte unelte](help/compare.md). Acolo se spune când luna nu este alegerea potrivită.

## Stare

Luna este pre-alpha. Funcțiile marcate ca finalizate funcționează și au teste, dar te aștepți la schimbări incompatibile. Prima versiune lansată este Alba (0.1.0): [descarcă-o sau compilează luna din sursă](start/install.md).

Luna rulează pe x86_64 Linux. Compilează programe pentru `linux/amd64`, `linux/arm64` și `linux/rv64`. Compilează și programe pentru Windows (`windows/amd64`) și macOS (`macos/arm64`, `macos/amd64`), cu mai puține module `@std` deocamdată (vezi [Ținte](reference/targets.md)). WebAssembly este planificat.

## Pentru agenții AI

[`llms.txt`](llms.txt) listează fiecare pagină a acestui site ca Markdown. [`llms-full.txt`](llms-full.txt) conține întreaga referință API într-un singur fișier.
