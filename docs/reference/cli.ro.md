---
title: Comanda luna
order: 10
---

# Comanda luna

Această pagină listează fiecare comandă și fiecare opțiune a lui `luna`. Fiecare bloc este textul pe care îl afișează `luna <command> --help`, copiat dintr-o rulare reală cu un mediu gol (`env -i`), deci textul este în engleză.

## Comenzi

| Comandă | Ce face |
|---|---|
| `run` | Rulează un script Lua, sau intrarea proiectului. |
| `build` | Compilează un program, sau proiectul, în executabile statice. |
| `test` | Rulează testele scrise cu [`@std.test`]. |
| `init` | Creează un proiect cu `Luna.toml`, `src/` și `tests/`. |
| `task` | Rulează sarcinile din tabelul `[tasks]` al proiectului. |
| `add` | Adaugă dependențe: depozite git. |
| `tidy` | Aliniază `Luna.toml` și `Luna.lock` la cod. |
| `lint` | Verifică codul Lua pentru erori și stil. |
| `fmt` | Formatează codul Lua în stilul luna. |
| `lsp` | Servește un editor cu LuaLS, lint-urile luna și stilul luna. |
| `doc` | Compilează site-ul de documentație al unui proiect, sau arată un nume. |
| `version` | Afișează versiunea. `-V` și `--version` fac același lucru. |
| `completion` | Afișează un script de completare pentru `bash`, `zsh` sau `fish`. |
| `help` | Afișează ajutorul unei comenzi: `luna help run` afișează același text ca `luna run --help`. |

Uneltele integrate `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` și `readelf` sunt și ele comenzi. Iau argumentele uneltelor LLVM pe care le înlocuiesc. Vezi [Compilează C cu luna cc](../guides/native.md).

`luna --explain <code>` explică un cod de eroare, de avertisment sau de lint. Vezi [Coduri de eroare și lint](codes.md). `luna --tour` servește documentația proprie a lui luna, ghidurile și referința lui `@std`, pe `localhost`. `luna --llms` afișează pe stdout un ghid pentru agenții de programare cu AI: cum se folosește luna, unde e documentația lui și lista modulelor `@std`.

## Coduri de ieșire

| Cod | Înseamnă |
|---|---|
| `0` | Comanda a reușit. |
| `1` | O eroare a utilizatorului: lipsește un fișier, `Luna.toml` e greșit, o compilare sau un test a eșuat, linterul a găsit o eroare, sau `luna fmt --check` a găsit un fișier care s-ar schimba. |
| `2` | O eroare de utilizare: o comandă sau o opțiune necunoscută. Luna afișează indicația de ajutor. |

`luna run` se încheie și cu codul de ieșire al scriptului. Un script care apelează `os.exit(3)` se încheie cu `3`. Un script care ridică o eroare pe care nu o prinde se încheie cu `1`.

O eroare de utilizare afișează codul ei și o indicație:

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

Opțiunile `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` și `--no-prompt` dau permisiuni scriptului de compilare al proiectului, în `luna build`, `luna run` și `luna test`. Vezi [Rulează cod înainte de compilare](../guides/build-script.md).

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

Fără nume, `luna task` listează sarcinile. Cu nume, rulează fiecare sarcină după `depends` ale ei, o singură dată, din rădăcina proiectului. Prima sarcină care eșuează oprește rularea, iar `luna task` iese cu codul acelei sarcini, sau cu `128` plus numărul semnalului când a omorât-o un semnal. Argumentele de după `--` merg la singura sarcină numită. În afara unui proiect eșuează cu `E0607`. Vezi [Rulează sarcinile unui proiect](../guides/project-tasks.md).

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

`luna add` numește fiecare dependență (`<gazdă>/<cale>`, calea unui depozit git), o scrie în `[dependencies]`, o rezolvă cu ce fixează `Luna.lock`, descarcă și verifică fișierele după hash și scrie `Luna.lock` și `.luna/deps/`. Afișează `+` pentru un pachet adăugat, `~` pentru unul schimbat și `-` pentru unul eliminat. În afara unui proiect eșuează cu `E0607`. Vezi [Folosește bibliotecile altora](../guides/dependencies.md).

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

`luna tidy` citește modulele pe care le cere proiectul, rezolvă dependențele din `Luna.toml` care lipsesc din `Luna.lock`, elimină dependențele directe pe care nimic nu le cere (și pachetele la care nu ajunge nimic), descarcă fișierele lipsă și verifică fiecare arbore fixat cu hash-ul lui (`E1203` dacă nu se potrivește). Un modul pe care nicio dependență nu îl oferă este `E1202`. `--check` nu schimbă și nu descarcă nimic, listează ce s-ar schimba și iese cu 1 dacă ceva s-ar schimba. Vezi [Folosește bibliotecile altora](../guides/dependencies.md).

## `luna lint`

Fără căi, verifică proiectul, deci are nevoie de un `Luna.toml` aici sau într-un director de deasupra; în afara unui proiect eșuează cu `E0612`. Numește căile pe care le verifici pentru orice altceva.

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

Fără căi, formatează proiectul, deci are nevoie de un `Luna.toml` aici sau într-un director de deasupra; în afara unui proiect eșuează cu `E0904`. Numește fișiere sau directoare (`luna fmt src/ main.lua`, sau ce extinde shell-ul tău) sau dă `-` pentru stdin ca să funcționeze oriunde.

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

## Completarea în shell

Afișează scriptul de completare al shell-ului tău și salvează-l acolo unde shell-ul citește completările. Fiecare shell are calea lui. De exemplu, bash citește `~/.local/share/bash-completion/completions/luna`. Rulează `luna completion bash` (sau `zsh` ori `fish`) ca să vezi scriptul.

## Vezi și

- [Variabile de mediu](environment.md): ce citește luna din mediu.
- [Luna.toml](toml.md): valorile implicite ale opțiunilor pe care le setează un proiect.
