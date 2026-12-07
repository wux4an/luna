---
title: luna
order: 0
---

# luna

Luna és un runtime i un toolchain de Lua 5.1 en un sol executable estàtic. `luna run` executa un script Lua. `luna build` converteix el mateix script en un binari autònom, sense runtime ni biblioteca compartida per instal·lar.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Compila el script en un sol fitxer i, després, executa aquest fitxer en qualsevol màquina x86_64 Linux:

```sh
luna build hello.lua -o hello
./hello
```

Demana una salutació al servidor des d'un altre terminal:

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

El binari conté la VM de Lua i només els mòduls estàndard que el programa fa servir. L'executable `luna` també conté un compilador de C i de C++, de manera que `luna cc` i `luna c++` també compilen aquests programes.

## Quatre maneres d'entrar

- **Primera vegada amb Lua?** Llegeix [Comença aquí](start/index.md) i, després, [Un recorregut per Lua](tour/index.md).
- **Coneixes Lua?** Llegeix [Conceptes](concepts/index.md) i, després, [Construeix un programa real](projects/index.md).
- **Necessites una resposta ara?** Mira a les [guies pràctiques](guides/index.md), al [receptari](cookbook/index.md) o a la [biblioteca estàndard](std/index.md).
- **Avaluant luna?** Llegeix [luna i altres eines](help/compare.md). Explica quan luna no és l'eina adequada.

## Estat

Luna és pre-alpha. Les funcions marcades com a fetes funcionen i tenen proves, però cal esperar canvis que trenquin la compatibilitat. La primera versió publicada és Alba (0.1.0): [descarrega-la o compila luna des del codi font](start/install.md).

Luna funciona en x86_64 Linux. Compila programes per a `linux/amd64`, `linux/arm64` i `linux/rv64`. També compila programes per a Windows (`windows/amd64`) i macOS (`macos/arm64`, `macos/amd64`), amb menys mòduls de `@std` de moment (vegeu [Objectius](reference/targets.md)). WebAssembly està previst.

## Per als agents d'IA

[`llms.txt`](llms.txt) enumera cada pàgina d'aquest lloc en Markdown. [`llms-full.txt`](llms-full.txt) conté tota la referència de l'API en un sol fitxer.
