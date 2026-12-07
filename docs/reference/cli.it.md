---
title: Il comando luna
order: 10
---

# Il comando luna

Questa pagina elenca ogni comando e ogni flag di `luna`. Ogni blocco è il testo che stampa `luna <command> --help`, copiato da un'esecuzione reale con un ambiente vuoto (`env -i`), quindi il testo è in inglese.

## Comandi

| Comando | Cosa fa |
|---|---|
| `run` | Esegue uno script Lua, o il punto di ingresso del progetto. |
| `build` | Compila un programma, o il progetto, in eseguibili statici. |
| `test` | Esegue i test scritti con [`@std.test`]. |
| `init` | Crea un progetto con `Luna.toml`, `src/` e `tests/`. |
| `task` | Esegue i task della tabella `[tasks]` del progetto. |
| `add` | Aggiunge dipendenze: repository git. |
| `tidy` | Allinea `Luna.toml` e `Luna.lock` al codice. |
| `lint` | Controlla il codice Lua: bug e stile. |
| `fmt` | Formatta il codice Lua nello stile di luna. |
| `lsp` | Serve un editor con LuaLS, i lint di luna e lo stile di luna. |
| `doc` | Costruisce il sito della documentazione di un progetto, o mostra un solo nome. |
| `version` | Mostra la versione. `-V` e `--version` fanno lo stesso. |
| `completion` | Stampa uno script di completamento per `bash`, `zsh` o `fish`. |
| `help` | Mostra l'aiuto di un comando: `luna help run` stampa lo stesso testo di `luna run --help`. |

Anche gli strumenti integrati `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` e `readelf` sono comandi. Accettano gli argomenti degli strumenti LLVM che sostituiscono. Vedi [Compilare C con luna cc](../guides/native.md).

`luna --explain <code>` spiega un errore, un avviso o un codice di lint. Vedi [Codici di errore e di lint](codes.md). `luna --tour` serve la documentazione di luna, le sue guide e il riferimento di `@std`, su `localhost`. `luna --llms` stampa su stdout un promemoria per gli agenti di codifica AI: come usare luna, dove si trova la sua documentazione e l'elenco dei moduli di `@std`.

## Codici di uscita

| Codice | Significato |
|---|---|
| `0` | Il comando è riuscito. |
| `1` | Un errore dell'utente: un file manca, `Luna.toml` è sbagliato, una compilazione o un test è fallito, il linter ha trovato un errore, oppure `luna fmt --check` ha trovato un file che cambierebbe. |
| `2` | Un errore d'uso: un comando o un flag sconosciuto. Luna stampa il suggerimento dell'aiuto. |

`luna run` termina anche con il codice di uscita dello script. Uno script che chiama `os.exit(3)` termina con `3`. Uno script che solleva un errore che non intercetta termina con `1`.

Un errore d'uso stampa il proprio codice e un suggerimento:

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

I flag `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` e `--no-prompt` danno permessi allo script di compilazione del progetto, in `luna build`, `luna run` e `luna test`. Vedi [Esegui codice prima della compilazione](../guides/build-script.md).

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

Senza nomi, `luna task` elenca i task. Con dei nomi, esegue ogni task dopo i suoi `depends`, una sola volta, dalla radice del progetto. Il primo task che fallisce ferma l'esecuzione, e `luna task` termina con il codice di quel task, o con `128` più il numero del segnale quando un segnale lo ha ucciso. Gli argomenti dopo `--` vanno all'unico task nominato. Fuori da un progetto fallisce con `E0607`. Vedi [Esegui i task di un progetto](../guides/project-tasks.md).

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

`luna add` nomina ogni dipendenza (`<host>/<percorso>`, il percorso di un repository git), la scrive in `[dependencies]`, la risolve con ciò che fissa `Luna.lock`, scarica e controlla i file con il loro hash, e scrive `Luna.lock` e `.luna/deps/`. Stampa `+` per un pacchetto aggiunto, `~` per uno cambiato e `-` per uno tolto. Fuori da un progetto fallisce con `E0607`. Vedi [Usare le librerie di altri](../guides/dependencies.md).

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

`luna tidy` legge i moduli che il progetto richiede, risolve le dipendenze di `Luna.toml` che mancano in `Luna.lock`, toglie le dipendenze dirette che nulla richiede (e i pacchetti che nulla raggiunge), scarica i file mancanti e controlla ogni albero fissato con il suo hash (`E1203` se non coincide). Un modulo che nessuna dipendenza dà è `E1202`. `--check` non cambia né scarica nulla, elenca cosa cambierebbe ed esce con 1 se qualcosa cambierebbe. Vedi [Usare le librerie di altri](../guides/dependencies.md).

## `luna lint`

Senza percorsi controlla il progetto, quindi serve un `Luna.toml` qui o in una directory superiore; fuori da un progetto fallisce con `E0612`. Indica i percorsi da controllare per qualsiasi altra cosa.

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

Senza percorsi formatta il progetto, quindi serve un `Luna.toml` qui o in una directory superiore; fuori da un progetto fallisce con `E0904`. Indica file o directory (`luna fmt src/ main.lua`, o ciò che la shell espande), oppure usa `-` per lo stdin, che funziona ovunque.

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

## Completamento della shell

Stampa lo script di completamento della tua shell e salvalo dove la shell legge i completamenti. Ogni shell ha il proprio percorso. Per esempio, bash legge `~/.local/share/bash-completion/completions/luna`. Esegui `luna completion bash` (o `zsh` o `fish`) per vedere lo script.

## Vedi anche

- [Variabili d'ambiente](environment.md): ciò che luna legge dall'ambiente.
- [Luna.toml](toml.md): i valori di default dei flag che un progetto imposta.
