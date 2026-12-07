---
title: La comanda luna
order: 10
---

# La comanda luna

Aquesta pàgina enumera cada comanda i cada opció de `luna`. Cada bloc és el text que imprimeix `luna <comanda> --help`, copiat d'una execució real amb un entorn buit (`env -i`), per això el text és en anglès.

## Comandes

| Comanda | Què fa |
|---|---|
| `run` | Executa un script Lua, o l'entrada del projecte. |
| `build` | Compila un programa, o el projecte, en executables estàtics. |
| `test` | Executa les proves escrites amb [`@std.test`]. |
| `init` | Crea un projecte amb `Luna.toml`, `src/` i `tests/`. |
| `task` | Executa les tasques de la taula `[tasks]` del projecte. |
| `add` | Afegeix dependències: repositoris git. |
| `tidy` | Ajusta `Luna.toml` i `Luna.lock` al codi. |
| `lint` | Revisa el codi Lua per trobar errors i problemes d'estil. |
| `fmt` | Formata el codi Lua a l'estil de luna. |
| `lsp` | Serveix un editor amb LuaLS, els lints de luna i l'estil de luna. |
| `doc` | Compila el lloc de documentació d'un projecte, o mostra un nom. |
| `version` | Mostra la versió. `-V` i `--version` fan el mateix. |
| `completion` | Imprimeix un script de completat per a `bash`, `zsh` o `fish`. |
| `help` | Mostra l'ajuda d'una comanda: `luna help run` imprimeix el mateix text que `luna run --help`. |

Les eines integrades `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` i `readelf` també són comandes. Accepten els arguments de les eines LLVM que substitueixen. Vegeu [Compilar C amb luna cc](../guides/native.md).

`luna --explain <codi>` explica un error, un avís o un codi de lint. Vegeu [Codis d'error i de lint](codes.md). `luna --tour` serveix la documentació de luna, les seves guies i la referència de `@std`, a `localhost`. `luna --llms` imprimeix a la sortida estàndard un resum per a agents de programació d'IA: com fer servir luna, on és la seva documentació i la llista dels mòduls de `@std`.

## Codis de sortida

| Codi | Significat |
|---|---|
| `0` | La comanda ha reeixit. |
| `1` | Un error de l'usuari: falta un fitxer, `Luna.toml` és incorrecte, una compilació o una prova ha fallat, el linter ha trobat un error, o `luna fmt --check` ha trobat un fitxer que canviaria. |
| `2` | Un error d'ús: una comanda o una opció desconeguda. Luna imprimeix la pista d'ajuda. |

`luna run` també acaba amb el codi de sortida del script. Un script que crida `os.exit(3)` acaba amb `3`. Un script que llança un error que no captura acaba amb `1`.

Un error d'ús imprimeix el seu codi i una pista:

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

Les opcions `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` i `--no-prompt` donen permisos a l'script de compilació del projecte, a `luna build`, `luna run` i `luna test`. Vegeu [Executa codi abans de la compilació](../guides/build-script.md).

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

Sense noms, `luna task` llista les tasques. Amb noms, executa cada tasca després dels seus `depends`, una sola vegada, des de l'arrel del projecte. La primera tasca que falla atura l'execució, i `luna task` acaba amb el codi d'aquesta tasca, o amb `128` més el número del senyal quan un senyal la va matar. Els arguments després de `--` van a l'única tasca nomenada. Fora d'un projecte falla amb `E0607`. Vegeu [Executa les tasques d'un projecte](../guides/project-tasks.md).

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

`luna add` anomena cada dependència (`<host>/<ruta>`, la ruta d'un repositori git), l'escriu a `[dependencies]`, la resol amb el que fixa `Luna.lock`, descarrega i comprova els fitxers pel seu hash, i escriu `Luna.lock` i `.luna/deps/`. Imprimeix `+` per a un paquet afegit, `~` per a un de canviat i `-` per a un de tret. Fora d'un projecte falla amb `E0607`. Vegeu [Fer servir biblioteques d'altres](../guides/dependencies.md).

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

`luna tidy` llegeix els mòduls que el projecte requereix, resol les dependències de `Luna.toml` que falten a `Luna.lock`, treu les dependències directes que res no requereix (i els paquets que res no assoleix), descarrega els fitxers que falten i comprova cada arbre fixat amb el seu hash (`E1203` si no coincideix). Un mòdul que cap dependència dona és `E1202`. `--check` no canvia ni descarrega res, llista el que canviaria i surt amb 1 si alguna cosa canviaria. Vegeu [Fer servir biblioteques d'altres](../guides/dependencies.md).

## `luna lint`

Sense rutes, revisa el projecte, així que necessita un `Luna.toml` aquí o en un directori superior; fora d'un projecte falla amb `E0612`. Indiqueu les rutes per revisar qualsevol altra cosa.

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

Sense rutes, formata el projecte, així que necessita un `Luna.toml` aquí o en un directori superior; fora d'un projecte falla amb `E0904`. Indiqueu fitxers o directoris (`luna fmt src/ main.lua`, o el que el vostre shell expandeixi) o useu `-` per llegir de l'entrada estàndard i funcionar a qualsevol lloc.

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

## Completat de la shell

Imprimiu l'script de completat de la vostra shell i deseu-lo on la shell llegeix els completats. Cada shell té la seva pròpia ruta. Per exemple, bash llegeix `~/.local/share/bash-completion/completions/luna`. Executeu `luna completion bash` (o `zsh` o `fish`) per veure l'script.

## Vegeu també

- [Variables d'entorn](environment.md): què llegeix luna de l'entorn.
- [Luna.toml](toml.md): els valors per defecte de les opcions que un projecte fixa.
