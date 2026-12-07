---
title: El comando luna
order: 10
---

# El comando luna

Esta página lista cada comando y cada opción de `luna`. Cada bloque es el texto que imprime `luna <comando> --help`, copiado de una ejecución real con un entorno vacío (`env -i`), así que el texto está en inglés.

## Comandos

| Comando | Qué hace |
|---|---|
| `run` | Ejecuta un script de Lua, o la entrada del proyecto. |
| `build` | Compila un programa, o el proyecto, en ejecutables estáticos. |
| `test` | Ejecuta las pruebas escritas con [`@std.test`]. |
| `init` | Crea un proyecto con `Luna.toml`, `src/` y `tests/`. |
| `task` | Ejecuta las tareas de la tabla `[tasks]` del proyecto. |
| `add` | Añade dependencias: repositorios git. |
| `tidy` | Ajusta `Luna.toml` y `Luna.lock` al código. |
| `lint` | Revisa el código de Lua en busca de errores y de estilo. |
| `fmt` | Formatea el código de Lua con el estilo de luna. |
| `lsp` | Sirve a un editor con LuaLS, los lints de luna y el estilo de luna. |
| `doc` | Genera el sitio de documentación de un proyecto, o muestra un solo nombre. |
| `version` | Muestra la versión. `-V` y `--version` hacen lo mismo. |
| `completion` | Imprime un script de autocompletado para `bash`, `zsh` o `fish`. |
| `help` | Muestra la ayuda de un comando: `luna help run` imprime el mismo texto que `luna run --help`. |

Las herramientas de reemplazo `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` y `readelf` también son comandos. Aceptan los argumentos de las herramientas de LLVM que reemplazan. Consulta [Compila C con luna cc](../guides/native.md).

`luna --explain <código>` explica un código de error, advertencia o lint. Consulta [Códigos de error y de lint](codes.md). `luna --tour` sirve la documentación propia de luna, sus guías y la referencia de `@std`, en `localhost`. `luna --llms` imprime en la salida estándar una introducción para agentes de programación con IA: cómo usar luna, dónde está su documentación y la lista de módulos de `@std`.

## Códigos de salida

| Código | Significado |
|---|---|
| `0` | El comando terminó con éxito. |
| `1` | Un error del usuario: falta un archivo, `Luna.toml` es incorrecto, una compilación o una prueba falló, el linter encontró un error, o `luna fmt --check` encontró un archivo que cambiaría. |
| `2` | Un error de uso: un comando u opción desconocidos. Luna imprime la indicación de ayuda. |

`luna run` también termina con el código de salida del script. Un script que llama a `os.exit(3)` termina con `3`. Un script que lanza un error que no captura termina con `1`.

Un error de uso imprime su código y una indicación:

```text
error[E0701]: luna run: unknown flag --bogus
   = help: Run 'luna run --help' for usage.
   = note: `luna --explain E0701`
```

## `luna run`

```text
Run a Lua script, or the project's entry

Usage: luna run [options] [file] [args...]

Arguments:
  file  the script (default: the project's entry)
  args  the script's arguments (in `arg` and `...`)

Options:
  -A, --allow-all     give build.lua every permission
  --allow-env <a,b>   variables build.lua may read; bare: any
  --allow-net         let build.lua download (build.fetch)
  --allow-read <a,b>  paths build.lua may read; bare: any
  --allow-run <a,b>   programs build.lua may run; bare: any
  --clear             with --watch, clear the screen before each run
  --no-lint           when the program fails, do not ask the linter about the
                      error
  --no-prompt         never ask for a permission: refuse it
  --watch             restart it when a file it loaded (or Luna.toml) changes
  -h, --help          show this help

Examples:
  # a script and its arguments
  luna run app.lua --port 8080
  # the project's entry, restarted on changes
  luna run --watch
```

## `luna build`

```text
Compile a Lua program, or the project, into static executables

Usage: luna build [options] [input]

Arguments:
  input  the program's entry (default: the project's)

Options:
  -A, --allow-all                    give build.lua every permission
  --allow-env <a,b>                  variables build.lua may read; bare: any
  --allow-net                        let build.lua download (build.fetch)
  --allow-read <a,b>                 paths build.lua may read; bare: any
  --allow-run <a,b>                  programs build.lua may run; bare: any
  --no-lint                          do not lint the program before compiling it
  --no-prompt                        never ask for a permission: refuse it
  -O, --optimize <speed|size|debug>  what to optimize for (default: speed)
  -o, --output <path>                output binary (default: dist/<name> in a
                                     project, the input without .lua in the
                                     current directory otherwise); one target
                                     only
  -q, --quiet                        no build report
  -t, --target <target>...           os/arch (linux/amd64, linux/arm64,
                                     linux/rv64, windows/amd64, macos/arm64,
                                     macos/amd64), arch or triple; can be
                                     repeated; default: the host
  -v, --verbose                      show each step and each compiler command
  -h, --help                         show this help

Environment variables:
  LUNA_CACHE_DIR  where the compiled runtime and @std objects are kept
  XDG_CACHE_HOME  the cache's base without LUNA_CACHE_DIR (default: ~/.cache)

Examples:
  # a small binary of app.lua
  luna build app.lua -O size
  # the project, for two targets
  luna build -t linux/arm64 -t linux/rv64

Without an input file, builds the project (the nearest Luna.toml upwards):
entry, output directory, optimization and targets come from its [build] section,
and the options override them.
```

Las opciones `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` y `--no-prompt` dan permisos al script de compilación del proyecto, en `luna build`, `luna run` y `luna test`. Consulta [Ejecutar código antes de la compilación](../guides/build-script.md).

## `luna test`

```text
Run the tests (@std.test)

Usage: luna test [options] [paths...]

Arguments:
  paths  test files and directories (default: the project's [test] paths, or .)

Options:
  -A, --allow-all     give build.lua every permission
  --allow-env <a,b>   variables build.lua may read; bare: any
  --allow-net         let build.lua download (build.fetch)
  --allow-read <a,b>  paths build.lua may read; bare: any
  --allow-run <a,b>   programs build.lua may run; bare: any
  --bench             run the benchmarks (*_bench.lua, bench_*.lua; @std.bench)
                      instead of the tests, one file at a time
  --clear             with --watch, clear the screen before each run
  --filter <pattern>  run only the tests whose full name ("group > test")
                      matches the Lua pattern
  -j, --jobs <int>    files in parallel (default: [test] jobs, or the cores)
  --no-lint           do not ask the linter about the failures
  --no-prompt         never ask for a permission: refuse it
  --timeout <s>       kill a file after this many seconds, 0 = never (default:
                      [test] timeout, or 60)
  --update-snapshots  rewrite the snapshots (test.snapshot) that differ
  --watch             keep running: after the first run, re-run the test files
                      that load a changed file (and new test files)
  -h, --help          show this help

Examples:
  # only some tests
  luna test --filter 'json > decode'
  # 8 files at a time, 10 s each
  luna test -j 8 --timeout 10

In a directory it looks for test_*.lua and *_test.lua, recursively and without
entering hidden directories; a file given explicitly runs even if it does not
match. Each file runs in its own process, as with `luna run`.
```

## `luna init`

```text
Create a project (Luna.toml, src/, tests/)

Usage: luna init [options] [dir]

Arguments:
  dir  where (default: the current directory; created if missing)

Options:
  --name <value>  package name (default: the directory's name)
  --no-git        do not create a git repository
  -h, --help      show this help

Examples:
  # a project in ./hello
  luna init hello

Existing files are never overwritten.
```

## `luna task`

```text
Run the project's tasks (the [tasks] of Luna.toml)

Usage: luna task [options] [names...]

Arguments:
  names  the tasks to run (default: list them)

Options:
  --dry-run   print the tasks in the order they would run, and run none
  -h, --help  show this help

Examples:
  # a task, after its depends
  luna task check
  # a task, with arguments for it
  luna task gen -- --verbose
```

Sin nombres, `luna task` lista las tareas. Con nombres, ejecuta cada tarea después de sus `depends`, una sola vez, desde la raíz del proyecto. La primera tarea que falla detiene la ejecución, y `luna task` termina con el código de esa tarea, o con `128` más el número de la señal cuando una señal la mató. Los argumentos después de `--` van a la única tarea nombrada. Fuera de un proyecto falla con `E0607`. Consulta [Ejecutar las tareas de un proyecto](../guides/project-tasks.md).

## `luna add`

```text
Add dependencies: git repositories

Usage: luna add [options] <names...>

Arguments:
  names  the dependencies: <host>/<path>, with @version, @commit or @latest

Options:
  --offline   never use the network (an error for what must be fetched)
  -h, --help  show this help

Examples:
  # the latest tag of a git repository
  luna add github.com/rxi/json.lua
  # a git repository, in the 1.x series
  luna add github.com/ana/strings@v1.2
  # a git repository at a commit
  luna add github.com/ana/strings@4f1c0de
```

`luna add` nombra cada dependencia (`<host>/<ruta>`, la ruta de un repositorio git), la escribe en `[dependencies]`, la resuelve con lo que fija `Luna.lock`, descarga y comprueba los archivos por su hash, y escribe `Luna.lock` y `.luna/deps/`. Imprime `+` para un paquete añadido, `~` para uno cambiado y `-` para uno quitado. Fuera de un proyecto falla con `E0607`. Véase [Usar bibliotecas de otros](../guides/dependencies.md).

## `luna tidy`

```text
Make Luna.toml and Luna.lock true to the code

Usage: luna tidy [options]

Options:
  --check     change nothing: list what would change, and exit 1 if anything
              would
  --offline   never use the network (an error for what must be fetched)
  -h, --help  show this help

Examples:
  # add, remove and check what the code needs
  luna tidy
  # for CI: change nothing, fail if anything would change
  luna tidy --check
```

`luna tidy` lee los módulos que el proyecto requiere, resuelve las dependencias de `Luna.toml` que faltan en `Luna.lock`, quita las dependencias directas que nada requiere (y los paquetes que nada alcanza), descarga los archivos que faltan y comprueba cada árbol fijado contra su hash (`E1203` si no coincide). Un módulo que ninguna dependencia da es `E1202`. `--check` no cambia ni descarga nada, lista lo que cambiaría y sale con 1 si algo cambiaría. Véase [Usar bibliotecas de otros](../guides/dependencies.md).

## `luna lint`

Sin rutas, revisa el proyecto, así que necesita un `Luna.toml` aquí o en un directorio superior; fuera de un proyecto falla con `E0612`. Indica las rutas para revisar cualquier otra cosa.

```text
Check Lua code for bugs and style (like Clippy)

Usage: luna lint [options] [paths...]

Arguments:
  paths  files and directories (default: the project)

Options:
  -A, --allow <lint>...         allow (silence) a lint, a code or a group
  -D, --deny <lint>...          make a lint, a code or a group an error (-D
                                warnings: every warning)
  --fix                         apply the fixes lints mark safe, then report
                                what is left
  --format <pretty|short|json>  pretty (default), short (one line each) or json
                                (one object each)
  --list                        list every lint: code, name, group, default
                                level
  -W, --warn <lint>...          warn for a lint, a code or a group
  -h, --help                    show this help

Examples:
  # the whole project
  luna lint
  # src/, every warning an error (for CI)
  luna lint -D warnings src
  # fix what can be fixed safely
  luna lint --fix

Silence one place with a comment: ---@diagnostic disable-next-line: <name>.
Levels for the project go in Luna.toml's [lint.levels].
```

## `luna fmt`

Sin rutas, formatea el proyecto, así que necesita un `Luna.toml` aquí o en un directorio superior; fuera de un proyecto falla con `E0904`. Indica archivos o directorios (`luna fmt src/ main.lua`, o lo que expanda tu shell), o da `-` para leer de la entrada estándar y funcionar en cualquier lugar.

```text
Format Lua code in luna's style (Luna.toml's [fmt])

Usage: luna fmt [options] [paths...]

Arguments:
  paths  files and directories (default: the project); - formats stdin to stdout

Options:
  --check     rewrite nothing: list the files that would change, exit 1 if any
  -h, --help  show this help

Examples:
  # the whole project
  luna fmt
  # for CI: exit 1 when a file is not formatted
  luna fmt --check

The style is the default of luna (2 spaces, 120 columns, double quotes) with
Luna.toml's [fmt] over it: any option of the formatter, by name. See
internals/specs/luna-fmt.md.
```

## `luna lsp`

```text
Serve editors: LuaLS with luna's lints and style

Usage: luna lsp [options]

Options:
  --stdio     talk over stdin and stdout (the default; editors' clients add it)
  -h, --help  show this help

Examples:
  # started by the editor, which talks to it over stdin and stdout
  luna lsp

Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting
is luna fmt's. See docs/start/editors.md for each editor's configuration.
```

## `luna doc`

```text
Document the project from its annotated Lua (or show one name)

Usage: luna doc [options] [names...]

Arguments:
  names  a name (greet.hello, User:greeting, @std.fs.read), @std (its modules),
         or Lua files

Options:
  --annotate          write the ---@param and ---@return types LuaLS infers (the
                      paths: files or directories)
  --check             run the examples of the docs (doctests); write nothing
  --coverage          how much of the public API has docs and examples, per
                      module
  --fix               run the examples and write the values the code gives after
                      their -->
  --format <md|json>  md (one file per module and type) or json (the model)
  -o, --output <dir>  where --format writes (a directory; - is stdout)
  --port <int>        with --serve, the first port tried (default 4242)
  --private           also what is private (_name, ---@private, ---@package)
  --serve             serve the site on localhost, rebuilt and reloaded on every
                      change
  -h, --help          show this help

Examples:
  # the project's site, in [doc] output (dist/doc)
  luna doc
  # one function, in the terminal
  luna doc greet.hello
  # the modules of @std, in the terminal
  luna doc @std
  # a name of @std
  luna doc @std.fs.read
  # a file, in the terminal (in a project or not)
  luna doc ./hello.lua
  # Markdown, one file per module, in [doc] output
  luna doc --format md
  # run the examples of the docs, as luna test does
  luna doc --check
  # write the types LuaLS infers into src/
  luna doc --annotate src
  # the share of documented items, per module
  luna doc --coverage
  # write the docs with the site open in a browser: it reloads on save
  luna doc --serve

A name is the project's, then @std's; it needs a project. Files and @std work
anywhere. See internals/specs/luna-doc.md.
```

## `luna version`

```text
Show the version (also -V, --version)

Usage: luna version [options]

Options:
  -h, --help  show this help
```

## `luna completion`

```text
Usage: luna completion <bash|zsh|fish>

Prints a script that completes the commands and flags
of luna in that shell:

  luna completion bash > ~/.local/share/bash-completion/completions/luna
```

## Autocompletado de la shell

Imprime el script de autocompletado de tu shell y guárdalo donde la shell lee los autocompletados. Cada shell tiene su propia ruta. Por ejemplo, bash lee `~/.local/share/bash-completion/completions/luna`. Ejecuta `luna completion bash` (o `zsh` o `fish`) para ver el script.

## Ver también

- [Variables de entorno](environment.md): lo que luna lee del entorno.
- [Luna.toml](toml.md): los valores por defecto de las opciones que un proyecto define.
