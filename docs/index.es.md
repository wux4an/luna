---
title: luna
order: 0
---

# luna

Luna es un runtime y un toolchain de Lua 5.1 en un solo ejecutable estático. `luna run` ejecuta un script de Lua. `luna build` convierte ese mismo script en un binario independiente, sin runtime ni biblioteca compartida que instalar.

```lua no-run
local server = require("@std.http.server")

local app = server.app()
app:get("/", function(c) return c:text("Hello from one file") end)
app:get("/hello/:name", function(c) return c:json({hello = c:param("name")}) end)
assert(app:listen(":8080"))
```

Compila el script en un solo archivo y ejecuta ese archivo en cualquier máquina Linux x86_64:

```sh
luna build hello.lua -o hello
./hello
```

Pide un saludo al servidor desde otra terminal:

```sh
curl localhost:8080/hello/Ada
```

```text
{"hello":"Ada"}
```

El binario contiene la máquina virtual de Lua y solo los módulos estándar que usa el programa. El ejecutable `luna` también contiene un compilador de C y C++, así que `luna cc` y `luna c++` compilan esos programas también.

## Cuatro formas de empezar

- **¿Primera vez con Lua?** Lee [Empieza aquí](start/index.md) y luego [Un recorrido por Lua](tour/index.md).
- **¿Ya conoces Lua?** Lee [Conceptos](concepts/index.md) y luego [Construye un programa real](projects/index.md).
- **¿Necesitas una respuesta ya?** Busca en las [guías prácticas](guides/index.md), el [libro de recetas](cookbook/index.md) o la [biblioteca estándar](std/index.md).
- **¿Evalúas luna?** Lee [luna y otras herramientas](help/compare.md). Explica cuándo luna no es la herramienta adecuada.

## Estado

Luna está en pre-alpha. Las funciones marcadas como terminadas funcionan y tienen pruebas, pero espera cambios incompatibles. La primera versión publicada es Alba (0.1.0): [descárgala o compila luna desde el código fuente](start/install.md).

Luna se ejecuta en Linux x86_64. Compila programas para `linux/amd64`, `linux/arm64` y `linux/rv64`. También compila programas para Windows (`windows/amd64`) y macOS (`macos/arm64`, `macos/amd64`), con menos módulos de `@std` por ahora (ver [Targets](reference/targets.md)). WebAssembly está planificado.

## Para agentes de IA

[`llms.txt`](llms.txt) lista cada página de este sitio en Markdown. [`llms-full.txt`](llms-full.txt) contiene toda la referencia de la API en un solo archivo.
