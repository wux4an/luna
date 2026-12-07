---
title: La commande luna
order: 10
---

# La commande luna

Cette page liste chaque commande et chaque option de `luna`. Chaque bloc est le texte que `luna <command> --help` affiche, copié d'une vraie exécution avec un environnement vide (`env -i`) ; le texte est donc en anglais.

## Commandes

| Commande | Ce qu'elle fait |
|---|---|
| `run` | Lance un script Lua, ou l'entrée du projet. |
| `build` | Compile un programme, ou le projet, en exécutables statiques. |
| `test` | Lance les tests écrits avec [`@std.test`]. |
| `init` | Crée un projet avec `Luna.toml`, `src/` et `tests/`. |
| `task` | Lance les tâches de la table `[tasks]` du projet. |
| `add` | Ajoute des dépendances : dépôts git. |
| `tidy` | Aligne `Luna.toml` et `Luna.lock` sur le code. |
| `lint` | Vérifie le code Lua : bogues et style. |
| `fmt` | Formate le code Lua au style de luna. |
| `lsp` | Sert un éditeur avec LuaLS, les lints de luna et le style de luna. |
| `doc` | Compile le site de documentation d'un projet, ou affiche un nom. |
| `version` | Affiche la version. `-V` et `--version` font la même chose. |
| `completion` | Affiche un script de complétion pour `bash`, `zsh` ou `fish`. |
| `help` | Affiche l'aide d'une commande : `luna help run` affiche le même texte que `luna run --help`. |

Les outils intégrés `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` et `readelf` sont aussi des commandes. Ils prennent les arguments des outils LLVM qu'ils remplacent. Voir [Compiler du C avec luna cc](../guides/native.md).

`luna --explain <code>` explique une erreur, un avertissement ou un code de lint. Voir [Codes d'erreur et de lint](codes.md). `luna --tour` sert la documentation de luna elle-même, ses guides et la référence de `@std`, sur `localhost`. `luna --llms` affiche sur la sortie standard un guide pour les agents de codage IA : comment utiliser luna, où se trouve sa documentation et la liste des modules `@std`.

## Codes de sortie

| Code | Signification |
|---|---|
| `0` | La commande a réussi. |
| `1` | Une erreur de l'utilisateur : un fichier manque, `Luna.toml` est incorrect, une compilation ou un test a échoué, le linter a trouvé une erreur, ou `luna fmt --check` a trouvé un fichier qui changerait. |
| `2` | Une erreur d'utilisation : une commande ou une option inconnue. Luna affiche l'indication d'aide. |

`luna run` se termine aussi avec le code de sortie du script. Un script qui appelle `os.exit(3)` se termine avec `3`. Un script qui lève une erreur qu'il n'attrape pas se termine avec `1`.

Une erreur d'utilisation affiche son code et une indication :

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

Les options `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` et `--no-prompt` donnent des permissions au script de compilation du projet, dans `luna build`, `luna run` et `luna test`. Voir [Exécuter du code avant la compilation](../guides/build-script.md).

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

Sans nom, `luna task` liste les tâches. Avec des noms, il lance chaque tâche après ses `depends`, une seule fois, depuis la racine du projet. La première tâche qui échoue arrête l'exécution, et `luna task` termine avec le code de cette tâche, ou avec `128` plus le numéro du signal quand un signal l'a tuée. Les arguments après `--` vont à la seule tâche nommée. Hors d'un projet, il échoue avec `E0607`. Voir [Lancer les tâches d'un projet](../guides/project-tasks.md).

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

`luna add` nomme chaque dépendance (`<hôte>/<chemin>`, le chemin d'un dépôt git), l'écrit dans `[dependencies]`, la résout avec ce que fixe `Luna.lock`, télécharge et vérifie les fichiers par leur hash, puis écrit `Luna.lock` et `.luna/deps/`. Il affiche `+` pour un paquet ajouté, `~` pour un changé et `-` pour un retiré. Hors d'un projet il échoue avec `E0607`. Voir [Utiliser les bibliothèques des autres](../guides/dependencies.md).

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

`luna tidy` lit les modules que le projet requiert, résout les dépendances de `Luna.toml` absentes de `Luna.lock`, retire les dépendances directes que rien ne requiert (et les paquets que rien n'atteint), télécharge les fichiers manquants et vérifie chaque arbre fixé avec son hash (`E1203` en cas d'écart). Un module qu'aucune dépendance ne fournit est `E1202`. `--check` ne change ni ne télécharge rien, liste ce qui changerait et sort avec 1 si quelque chose changerait. Voir [Utiliser les bibliothèques des autres](../guides/dependencies.md).

## `luna lint`

Sans chemins, la commande vérifie le projet : il faut donc un `Luna.toml` ici ou dans un dossier au-dessus. Hors d'un projet, elle échoue avec `E0612`. Donnez les chemins à vérifier dans tous les autres cas.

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

Sans chemins, la commande formate le projet : il faut donc un `Luna.toml` ici ou dans un dossier au-dessus. Hors d'un projet, elle échoue avec `E0904`. Donnez des fichiers ou des dossiers (`luna fmt src/ main.lua`, ou ce que votre shell développe), ou donnez `-` pour que l'entrée standard fonctionne partout.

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

## Complétion du shell

Affichez le script de complétion de votre shell, puis enregistrez-le là où le shell lit les complétions. Chaque shell a son propre chemin. Par exemple, bash lit `~/.local/share/bash-completion/completions/luna`. Lancez `luna completion bash` (ou `zsh` ou `fish`) pour voir le script.

## Voir aussi

- [Variables d'environnement](environment.md) : ce que luna lit dans l'environnement.
- [Luna.toml](toml.md) : les valeurs par défaut des options qu'un projet définit.
