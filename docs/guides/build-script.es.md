---
title: Ejecutar código antes de la compilación
order: 120
---

# Ejecutar código antes de la compilación

Un proyecto puede tener un `build.lua` en su raíz. `luna build` lo ejecuta antes de compilar el programa, como Cargo ejecuta `build.rs`. El script genera módulos y archivos Lua, compila C con el compilador de luna, descarga fuentes, ejecuta herramientas y dice qué enlazar. Después la compilación sigue con lo que el script hizo.

El script usa [`@std.build`], que existe solo en `build.lua`. Los ejemplos de abajo se muestran como se escriben en ese archivo, así que sus bloques no se ejecutan en las pruebas.

## Cuándo se ejecuta el script

`luna build`, `luna run` y `luna test` ejecutan primero `build.lua`, en modo proyecto. `luna run app.lua` y `luna build app.lua` nunca lo ejecutan, y `luna lint`, `luna doc` y `luna lsp` leen lo que generó la última ejecución.

`luna build` ejecuta el script una vez por cada target. `luna run` y `luna test` lo ejecutan para esta máquina, en modo `debug`.

El script se ejecuta de nuevo solo cuando cambió algo que leyó: un archivo que leyó, los archivos que incluye una fuente C, una variable de entorno, un permiso que se le dio o se le negó, el propio `build.lua`, luna, el target, el modo, `SOURCE_DATE_EPOCH` o `[build]`. Si no, luna reutiliza los resultados. Un archivo que solo lee una herramienta, como un esquema, necesita `build.input("schema.sql")`.

Para usar otro archivo, o ninguno, define `script` en `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` no ejecuta ningún script.

## Generar un módulo y un archivo

`build.module` añade un módulo Lua al programa. `build.file` añade un archivo que [`embed.file`] lee como `@build/<ruta>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

El programa llama a `require("version")` y a `embed.file("@build/banner.txt")`. Funcionan igual en `luna run`, `luna test` y un binario compilado. El módulo no puede tener el nombre de un módulo de tus fuentes: eso es el error `E1104`.

`build.target` es para qué es el programa, y `build.host` es la máquina que ejecuta la compilación. Para dar forma al programa, usa `build.target`.

## Compilar C en un módulo nativo

`build.cc` compila C y C++ con el compilador de luna, para el target o, con `host = true`, para esta máquina. `build.native` enlaza los objetos en el programa como un módulo:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

El archivo C exporta `luaopen_fast`, y el programa llama a `require("fast")`. Un programa que no requiere el módulo no lo contiene. Los objetos se guardan según lo que lee el compilador, así que una segunda ejecución no compila nada.

El compilador sigue las reglas del script. Escribe solo en la caché de luna, y un archivo que lee (un header, un archivo de `#embed`, una fuente) fuera del proyecto necesita `read:<ruta>` (`E1102`). `flags` acepta solo flags que no pueden nombrar un archivo: advertencias (`-W<nombre>`), optimización (`-O`), opciones de generación de código de `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` y `-std`. Cualquier otro flag (`-o`, `-MF`, `-include`, `-I`, `@archivo`, `-fproc-stat-report=…`) se rechaza (`E1103`): usa `includes`, `defines` y `std`. Una fuente puede preguntar con `__has_include` si existe un archivo fuera del proyecto; no averigua nada más. Una fuente es C o C++ (`.c`, `.cc`, `.cpp`, `.cxx`): los archivos de ensamblador, y el ensamblador en línea con `.incbin`, `.include`, `.macro` o `.rept` (el ensamblador lee archivos que la lista de dependencias no muestra), se rechazan (`E1103`).

luna es un binario estático y no carga objetos compartidos, así que un módulo nativo se enlaza en un programa. `luna build` lo enlaza. `luna run` compila el proyecto para esta máquina en modo `debug` y ejecuta ese programa. `luna test` hace lo mismo con cada archivo de prueba que requiere un módulo nativo (directamente o a través de un módulo de `src/`): compila ese archivo en un programa para esta máquina en modo `debug` y lo ejecuta con el mismo informe, filtro, límite de tiempo y snapshots. Los archivos que no requieren ninguno se ejecutan dentro de luna como siempre. Solo los benchmarks (`--bench`) y los doctests no pueden cargar un módulo nativo (`E1108`). Los `require` de un archivo de test se buscan cuando se construye el programa, como los busca `luna build`: un nombre escrito como cadena. Un `package.path` que el archivo cambia, o un nombre que calcula, no se sigue. Estos programas se enlazan de uno en uno, aun con `-j`.

## Ejecutar herramientas y descargar fuentes

`build.run` ejecuta luna, un programa que el script compiló, o un programa del host. Cada uno necesita el permiso `run`, más abajo. No usa shell. `build.executable` enlaza una herramienta, e `inputs` nombra los archivos que solo lee la herramienta:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` descarga un archivo una vez. Tú das el SHA-256 del archivo, y luna lo comprueba antes de que algo use los bytes. Un archivo con otro hash detiene la compilación (`E1109`). El archivo se guarda por su hash, así que una segunda compilación no lo descarga otra vez. Un script lee solo lo que descargó, no lo que descargaron otros proyectos:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Dar permisos

El script corre en un sandbox. Su propio código lee los archivos del proyecto y los de la instalación de luna que lee un compilador (sus headers y los del runtime), y escribe solo en `build.out`; luna escribe lo que el script pide (`build.module`, `build.file`, `build.install`) y la copia del editor, nunca a través de un enlace. Todo lo demás es un permiso, como en Deno:

| Permiso | Permite | Opción |
|---|---|---|
| `net` | `build.fetch` de una URL `http` o `https` | `--allow-net` |
| `run:<nombre>` | `build.run` de luna (`run:luna`), de un programa que el script compiló (`run:<su nombre>`) o de un programa del host | `--allow-run=<nombre>` |
| `env:<NOMBRE>` | `build.env("NOMBRE")` | `--allow-env=<NOMBRE>` |
| `read:<ruta>` | leer bajo ese directorio | `--allow-read=<ruta>` |

Las opciones `--allow-run`, `--allow-env` y `--allow-read` toman una lista separada por comas, y permiten todo lo de su tipo si no llevan valor. `-A` permite todo. Pon en `Luna.toml` los permisos que un proyecto siempre necesita:

```toml
[build]
allow = ["net", "run:docker"]
```

Cuando el script necesita un permiso que no diste y luna corre en una terminal, luna pregunta. `y` permite ese acceso para este comando, `n` lo rechaza, y `A` permite todos los accesos de ese tipo para este comando. No se recuerda nada. Sin terminal, o con `--no-prompt`, el acceso se rechaza, y el mensaje nombra la opción y la entrada de `allow` que lo dan (`E1102`).

El sandbox confina al script Lua en sí: lee los archivos del proyecto y los de la instalación de luna que lee un compilador (sus headers y los del runtime), y escribir fuera de `build.out` se rechaza (`E1103`). Un programa al que permites correr, luna y los programas que el script compiló incluidos, corre con tus derechos, fuera del sandbox: con `run:luna` el script puede ejecutar cualquier comando de luna, como `luna cc -o /cualquier/sitio`. Compilar con `build.cc` no necesita permiso, y el compilador sigue las reglas del script.

`allow` en el `Luna.toml` de un proyecto que clonas da esos permisos sin preguntar. Lee `[build]` y `build.lua` antes de ejecutar un proyecto que no es tuyo.

## Compilar sin programa Lua

Un proyecto puede ser solo su script de compilación. Define `entry = false`, y `luna build` ejecuta el script e instala lo que hizo en `dist/`, o en el directorio de `-o`:

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` no tiene programa que ejecutar en un proyecto así (`E1110`). `build.install` y el propio binario no escriben a través de un enlace: un `dist` que es un enlace, o un directorio del destino que lo es, se rechaza (`E1112`).

## Decir qué hiciste

`build.summary` dice a luna qué hizo el script. luna lo escribe como la última línea de la compilación, con su estilo y en su idioma:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` es obligatorio. `count` (un número entero), `unit`, `into` y `link` son texto opcional. `message` reemplaza la frase de luna, y los campos rellenan sus `{llaves}`:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

Los colores llegan a un terminal y se quitan en un pipe o con `NO_COLOR`. El script no puede preguntar al terminal su profundidad, así que dale una a `color.paint`. Cualquier otro carácter de control se quita. `build.summary` son datos y no necesita permiso. Llámalo una vez: una segunda llamada, un campo que no existe o un tipo equivocado es un error. Sin él, una compilación sin programa Lua dice cuántos archivos instaló.

## Usar los módulos generados en el editor

La última ejecución también copia los módulos y archivos a `.luna/build/` en el proyecto. `luna lint`, `luna doc` y `luna lsp` los leen allí, así que `require("version")` tiene sus tipos sin ejecutar el script. `luna init` añade `.luna/` a `.gitignore`. El editor ofrece `@std.build` solo en el script de compilación. Con varios targets, guarda los módulos del último. No se escribe a través de un enlace: si `.luna` es un enlace, luna lo avisa (`W1102`) y lo deja como está.

## Mantener la compilación reproducible

Las mismas fuentes dan el mismo binario, desde cualquier directorio. Los módulos generados se llaman `@build/<nombre>.lua`, y los objetos se compilan con los prefix maps de luna. El script no puede leer el reloj ni los números aleatorios: `os.time()` es `SOURCE_DATE_EPOCH`, o 0, y los números aleatorios son fijos. Las fuentes C ven lo mismo: `__DATE__`, `__TIME__` y `__TIMESTAMP__` son esa fecha. `tostring` de una tabla o una función muestra un número, no una dirección; el orden de `pairs` sobre claves que no son cadenas no es fijo, así que no dejes que decida lo que el script genera. `SOURCE_DATE_EPOCH` es un número entero de segundos en dígitos; cualquier otra cosa es `E1113`.

## Qué puede salir mal

- El script se detuvo con un error: el mensaje tiene la línea de `build.lua` (`E1101`).
- Falló un paso de C: primero van los mensajes del compilador (`E1106`).
- Se requirió `@std.build` fuera del script de compilación (`E1111`).

## Ver también

- [Compilar C con luna cc](native.md): usa el compilador a mano.
- [Incluir archivos dentro del binario](embed.md): lee los archivos que genera el script.
- [Configurar un proyecto](config.md): la tabla `[build]`.
