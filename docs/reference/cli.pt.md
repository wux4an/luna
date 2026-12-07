---
title: O comando luna
order: 10
---

# O comando luna

Esta página lista todos os comandos e flags do `luna`. Cada bloco é o texto que `luna <comando> --help` imprime, copiado de uma execução real com ambiente vazio (`env -i`), por isso o texto está em inglês.

## Comandos

| Comando | O que faz |
|---|---|
| `run` | Roda um script Lua, ou a entrada do projeto. |
| `build` | Compila um programa, ou o projeto, em executáveis estáticos. |
| `test` | Roda os testes escritos com [`@std.test`]. |
| `init` | Cria um projeto com `Luna.toml`, `src/` e `tests/`. |
| `task` | Executa as tarefas da tabela `[tasks]` do projeto. |
| `add` | Adiciona dependências: repositórios git. |
| `tidy` | Ajusta `Luna.toml` e `Luna.lock` ao código. |
| `lint` | Verifica o código Lua quanto a erros e estilo. |
| `fmt` | Formata o código Lua no estilo do luna. |
| `lsp` | Atende um editor com o LuaLS, os lints e o estilo do luna. |
| `doc` | Gera o site de documentação de um projeto, ou mostra um nome. |
| `version` | Mostra a versão. `-V` e `--version` fazem o mesmo. |
| `completion` | Imprime um script de autocompletar para `bash`, `zsh` ou `fish`. |
| `help` | Mostra a ajuda de um comando: `luna help run` imprime o mesmo texto que `luna run --help`. |

As ferramentas de substituição `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` e `readelf` também são comandos. Elas aceitam os argumentos das ferramentas LLVM que substituem. Veja [Compile C com luna cc](../guides/native.md).

`luna --explain <código>` explica um erro, aviso ou lint. Veja [Códigos de erro e de lint](codes.md). `luna --tour` serve a documentação do próprio luna, seus guias e a referência de `@std`, em `localhost`. `luna --llms` imprime, na saída padrão, um guia rápido para agentes de programação com IA: como usar o luna, onde fica a sua documentação e a lista de módulos de `@std`.

## Códigos de saída

| Código | Significado |
|---|---|
| `0` | O comando teve sucesso. |
| `1` | Um erro do usuário: um arquivo está faltando, o `Luna.toml` está errado, um build ou um teste falhou, o linter encontrou um erro, ou `luna fmt --check` encontrou um arquivo que mudaria. |
| `2` | Um erro de uso: um comando ou uma flag desconhecidos. O luna imprime a dica de ajuda. |

`luna run` também termina com o código de saída do script. Um script que chama `os.exit(3)` termina com `3`. Um script que lança um erro que não captura termina com `1`.

Um erro de uso imprime o seu código e uma dica:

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

As flags `--allow-net`, `--allow-run`, `--allow-env`, `--allow-read`, `-A` e `--no-prompt` dão permissões ao script de compilação do projeto, em `luna build`, `luna run` e `luna test`. Veja [Execute código antes da compilação](../guides/build-script.md).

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

Sem nomes, `luna task` lista as tarefas. Com nomes, executa cada tarefa depois dos seus `depends`, uma só vez, a partir da raiz do projeto. A primeira tarefa que falha interrompe a execução, e `luna task` termina com o código dessa tarefa, ou com `128` mais o número do sinal quando um sinal a matou. Os argumentos depois de `--` vão para a única tarefa nomeada. Fora de um projeto, falha com `E0607`. Veja [Execute as tarefas de um projeto](../guides/project-tasks.md).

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

`luna add` nomeia cada dependência (`<host>/<caminho>`, o caminho de um repositório git), a escreve em `[dependencies]`, a resolve com o que o `Luna.lock` fixa, baixa e confere os arquivos pelo hash, e escreve `Luna.lock` e `.luna/deps/`. Imprime `+` para um pacote adicionado, `~` para um alterado e `-` para um removido. Fora de um projeto falha com `E0607`. Veja [Usar bibliotecas de outros](../guides/dependencies.md).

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

`luna tidy` lê os módulos que o projeto requer, resolve as dependências do `Luna.toml` que faltam no `Luna.lock`, remove as dependências diretas que nada requer (e os pacotes que nada alcança), baixa os arquivos que faltam e confere cada árvore fixada com seu hash (`E1203` se não coincidir). Um módulo que nenhuma dependência dá é `E1202`. `--check` não muda nem baixa nada, lista o que mudaria e sai com 1 se algo mudaria. Veja [Usar bibliotecas de outros](../guides/dependencies.md).

## `luna lint`

Sem caminhos, ele verifica o projeto, então precisa de um `Luna.toml` aqui ou em um diretório acima; fora de um projeto falha com `E0612`. Indique os caminhos para verificar qualquer outra coisa.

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

Sem caminhos, ele formata o projeto, então precisa de um `Luna.toml` aqui ou em um diretório acima; fora de um projeto falha com `E0904`. Indique arquivos ou diretórios (`luna fmt src/ main.lua`, ou o que o seu shell expandir), ou use `-` para ler da entrada padrão e funcionar em qualquer lugar.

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

## Autocompletar no shell

Imprima o script de autocompletar do seu shell e salve-o onde o shell lê os autocompletares. Cada shell tem o seu próprio caminho. Por exemplo, o bash lê `~/.local/share/bash-completion/completions/luna`. Rode `luna completion bash` (ou `zsh` ou `fish`) para ver o script.

## Veja também

- [Variáveis de ambiente](environment.md): o que o luna lê do ambiente.
- [Luna.toml](toml.md): os padrões das flags que um projeto define.
