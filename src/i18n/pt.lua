-- luna in Portuguese: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- lê um programa da entrada padrão, e ela é um terminal: passe um programa por um pipe, ou use luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e precisa do código a executar: luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "executa código Lua da linha de comando (`luna -` lê do stdin): luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (quis dizer {name}?)",
  ["(an empty git repository)"] = "(um repositório git vazio)",
  [", {n} skipped"] = ", {n} pulados",
  [", {n} todo"] = ", {n} pend.",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check e --fix precisam de um projeto (um Luna.toml aqui ou acima)",
  ["--clear needs --watch"] = "--clear exige --watch",
  ["--watch cannot watch standard input"] = "--watch não vigia a entrada padrão",
  ["--port needs --serve"] = "--port precisa de --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o exige um só alvo ({n} dados): com vários, cada binário é <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 arquivos por vez, 10 s cada",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Um runtime Lua 5.1 e seu toolchain num só binário estático.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Um nome é do projeto, depois de @std; precisa de um projeto. Arquivos e @std funcionam em qualquer lugar. Veja internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Peça um: `luna doc <nome>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Peça um: `luna doc @std.fs.read`. Toda a documentação do luna, como site: `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilador C (driver do Clang)",
  ["C++ compiler"] = "Compilador C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Verifica o código Lua: erros e estilo (como o Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compila um programa Lua, ou o projeto, em executáveis estáticos",
  ["Contents"] = "Conteúdo",
  ["Contents of this page"] = "Nesta página",
  ["Copy and transform object files"] = "Copia e transforma arquivos objeto",
  ["Create a project (Luna.toml, src/, tests/)"] = "Cria um projeto (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Cria e modifica bibliotecas estáticas",
  ["Deprecated"] = "Obsoleto",
  ["Description"] = "Descrição",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "Os diagnósticos são os do luna lint (códigos, níveis, o [lint] do Luna.toml) e a formatação, a do luna fmt. Veja docs/start/editors.md para configurar cada editor.",
  ["Display the structure of an ELF file"] = "Mostra a estrutura de um arquivo ELF",
  ["Make Windows import libraries"] = "Cria bibliotecas de importação",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documenta o projeto a partir do Lua anotado (ou mostra um nome)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Ferramentas embutidas (mesmos argumentos que as do LLVM/binutils)",
  ["Errors"] = "Erros",
  ["Every documented name"] = "Nomes documentados",
  ["Existing files are never overwritten."] = "Nunca sobrescreve arquivos existentes.",
  ["Extends {types}"] = "Estende {types}",
  ["Fields"] = "Campos",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] = "Formata código Lua no estilo do luna ([fmt] do Luna.toml)",
  ["Found in the code"] = "No código",
  ["Functions"] = "Funções",
  ["Generate the index of a static library"] = "Gera o índice de uma biblioteca estática",
  ["Guides"] = "Guias",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "Num diretório procura test_*.lua e *_test.lua, de forma recursiva e sem entrar em diretórios ocultos; um arquivo dado explicitamente roda mesmo sem casar. Cada arquivo roda no seu próprio processo, como com `luna run`.",
  ["Index"] = "Índice",
  ["Language"] = "Idioma",
  ["List the symbols of an object file"] = "Lista os símbolos de um arquivo objeto",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS não terminou em {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS falhou (código {code}): {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS não está instalado em {path} (compile o luna com xmake)",
  ["LuaLS's report cannot be read: {message}"] = "o relatório do LuaLS não se lê: {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, um arquivo por módulo, em [doc] output",
  ["Mentioned in:"] = "Mencionado em:",
  ["Menu"] = "Menu",
  ["Metamethods"] = "Metamétodos",
  ["Methods"] = "Métodos",
  ["Modules"] = "Módulos",
  ["Nothing matches the search."] = "Nada corresponde à pesquisa.",
  ["Nothing to document here yet."] = "Ainda não há nada a documentar aqui.",
  ["Operators"] = "Operadores",
  ["Other"] = "Outros",
  ["Parameter"] = "Parâmetro",
  ["Parameters"] = "Parâmetros",
  ["Programs"] = "Programas",
  ["Re-exports"] = "Reexportados",
  ["Remove symbols and debug information"] = "Remove símbolos e informação de depuração",
  ["Returns"] = "Retorna",
  ["Returns nil, a message and a code."] = "Retorna nil, uma mensagem e um código.",
  ["Returns nil, a message and a code: {codes}."] = "Retorna nil, uma mensagem e um código: {codes}.",
  ["Run a Lua script, or the project's entry"] = "Executa um script Lua, ou a entrada do projeto",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Executa as tarefas do projeto ([tasks] do Luna.toml)",
  ["Run the tests (@std.test)"] = "Roda os testes (@std.test)",
  ["Search"] = "Buscar",
  ["Search names, text or signatures (string -> integer)"] = "Busque nomes, texto ou assinaturas (string -> integer)",
  ["Search the documentation"] = "Buscar na documentação",
  ["See also: {names}"] = "Veja também: {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Servir editores: LuaLS com os lints e o estilo do luna",
  ["Show the version (also -V, --version)"] = "Mostra a versão (também -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "mostra todos os campos do build: commit, Lua, LLVM, target",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Cale um lugar com um comentário: ---@diagnostic disable-next-line: <name>. Os níveis do projeto vão em [lint.levels] do Luna.toml.",
  ["Site"] = "Site",
  ["Skip to the content"] = "Ir ao conteúdo",
  ["Switch to the dark theme"] = "Mudar para o tema escuro",
  ["Switch to the light theme"] = "Mudar para o tema claro",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "As ferramentas embutidas também respondem pelo próprio nome: com um link `cc -> luna`, `cc hello.c` é o mesmo que `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "A busca precisa de JavaScript; o índice lista todos os nomes.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "O estilo é o do luna (2 espaços, 120 colunas, aspas duplas) com [fmt] do Luna.toml por cima: qualquer opção do formatador, por nome. Ver internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Esta página ainda não foi traduzida.",
  ["Type"] = "Tipo",
  ["Types"] = "Tipos",
  ["Values"] = "Valores",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Sem arquivo de entrada, compila o projeto (o Luna.toml mais próximo acima): entrada, diretório de saída, otimização e alvos vêm da seção [build], e as opções os substituem.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}): `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` está nos Topics de {module}, que não tem esse item",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` é privado: a documentação de um item público aponta para ele, que não tem página",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` não nomeia nada que a documentação do projeto ou de @std conheça",
  ["a file, in the terminal (in a project or not)"] = "um arquivo, no terminal (em um projeto ou não)",
  ["a message has a bad Content-Length: {value}"] = "uma mensagem tem um Content-Length inválido: {value}",
  ["a message has no Content-Length header"] = "uma mensagem não tem cabeçalho Content-Length",
  ["a message's header is too long"] = "cabeçalho de mensagem longo demais",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "um nome (greet.hello, User:greeting, @std.fs.read), @std (seus módulos) ou arquivos Lua",
  ["a name of @std"] = "um nome de @std",
  ["a project in ./hello"] = "um projeto em ./hello",
  ["a script and its arguments"] = "um script e seus argumentos",
  ["a small binary of app.lua"] = "um binário pequeno de app.lua",
  ["a task, after its depends"] = "uma tarefa, após seus depends",
  ["a task, with arguments for it"] = "uma tarefa, com argumentos para ela",
  ["alias"] = "alias",
  ["allow (silence) a lint, a code or a group"] = "permite (cala) um lint, código ou grupo",
  ["also what is private (_name, ---@private, ---@package)"] = "também o privado (_nome, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] =
  "aplica as correções seguras, depois informa o que resta",
  ["arguments after -- need exactly one task name"] = "os argumentos após -- precisam de um só nome de tarefa",
  ["cannot read {path}"] = "não lê {path}",
  ["class"] = "classe",
  ["code {code}"] = "código {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "cores mesmo sem terminal (0-3: nenhuma, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] = "falhou a compilação de {what}: {file} (veja o erro acima)",
  ["copy as Markdown"] = "copiar como Markdown",
  ["copy the link"] = "copiar o link",
  ["created project {name} in the current directory"] = "projeto {name} criado no diretório atual",
  ["created project {name} in {path}"] = "projeto {name} criado em {path}",
  ["dependency cycle: {path}"] = "ciclo em depends: {path}",
  ["do not ask the linter about the failures"] = "não consultar o linter sobre as falhas",
  ["do not create a git repository"] = "não criar um repositório git",
  ["do not lint the program before compiling it"] = "não verificar o programa antes de compilar",
  ["docs from {type}"] = "docs de {type}",
  ["documented"] = "documentado",
  ["does not exist: {path}"] = "não existe: {path}",
  ["embedded: {files}, {size}"] = "embutidos: {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "saiu com código {code}",
  ["exited with {how}"] = "saiu com {how}",
  ["exited without reporting ({how})"] = "saiu sem relatar ({how})",
  ["expected an error ({text}), but there was none"] = "esperava-se um erro ({text}), não houve",
  ["expected an error with {text}, got {got}"] = "esperava-se um erro com {text}, veio {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] = "explica um código de erro, aviso ou lint (E0101, L2050)",
  ["failures:"] = "falhas:",
  ["field"] = "campo",
  ["files and directories (default: the project)"] = "arquivos e diretórios (padrão: o projeto)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "arquivos e diretórios (padrão: o projeto); - formata stdin para stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] =
  "arquivos em paralelo (padrão: jobs de [test], ou núcleos)",
  ["fix what can be fixed safely"] = "corrige o que é seguro",
  ["for CI: exit 1 when a file is not formatted"] = "para CI: sai com 1 se um arquivo não está formatado",
  ["found by the linter: {code} {name}: {message}"] = "achado pelo linter: {code} {name}: {message}",
  ["from {type}"] = "de {type}",
  ["function"] = "função",
  ["guide"] = "guia",
  ["has nothing to run: set script, luna or depends"] = "não executa nada: defina script, luna ou depends",
  ["how much of the public API has docs and examples, per module"] =
  "quanto da API pública tem documentação e exemplos, por módulo",
  ["invalid define '{define}'"] = "define inválido '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nome de pacote inválido {name}: deve casar com [a-z][a-z0-9_-]* (no máximo 64 caracteres)",
  ["invalid pattern {pattern}"] = "padrão inválido {pattern}",
  ["invalid target: {target}"] = "alvo inválido: {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "seu formato de bytecode Lua ({bits} bits, {endian}-endian) difere do host; alvo ainda sem suporte",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "continuar rodando: após a primeira vez, repete os arquivos de teste que carregam um arquivo alterado (e os novos)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "mata um arquivo após estes segundos, 0 = nunca (padrão: timeout de [test], ou 60)",
  ["killed by signal {signal}"] = "morto pelo sinal {signal}",
  ["link failed (see the error above)"] = "falhou a ligação (veja o erro acima)",
  ["linking {what} failed (see the error above)"] = "falhou a ligação de {what} (veja o erro acima)",
  ["list every lint: code, name, group, default level"] = "lista cada lint: código, nome, grupo, nível",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std responde no terminal e não escreve nenhum site; para a documentação do luna como site, use luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc precisa de um projeto aqui (um Luna.toml aqui ou acima); arquivos e @std funcionam em qualquer lugar",
  ["luna doc serves localhost only"] = "luna doc só serve localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc aceita arquivos Lua, ou um nome; não ambos, nem vários nomes",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc: servindo o site em http://localhost:{port}/ (Ctrl-C o para)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc: {count} anotação(ões) escrita(s) em {files} arquivo(s); restam {left} (sem tipo que o LuaLS infira)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc: {count} valor(es) de exemplo reescritos",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc: {count} arquivo(s) em {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc: {count} página(s) em {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt mudaria este arquivo a partir desta linha",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt: {changed} de {total} arquivo(s) formatado(s)",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt: {changed} de {total} arquivo(s) mudaria(m)",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint: {count} correção(ões) em {files} arquivo(s)",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint: {errors} erro(s), {warnings} aviso(s) em {files} arquivo(s)",
  ["luna lsp: LuaLS stopped; restart the language server"] = "luna lsp: o LuaLS parou; reinicie o servidor de linguagem",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp: Luna.toml: {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "a documentação do luna não está instalada em {dir}; execute xmake para construí-la",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "idioma do luna: en, es, pt, fr, it, ro, ca (padrão: LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna: aplicar a correção de {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna: o tour pela documentação do luna está em http://localhost:{port}/ (Ctrl-C o encerra)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "torna erro um lint, código ou grupo (-D warnings: todo aviso)",
  ["md (one file per module and type) or json (the model)"] = "md (um arquivo por módulo e tipo) ou json (o modelo)",
  ["method"] = "método",
  ["module"] = "módulo",
  ["module not found: {name}"] = "módulo não encontrado: {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "deve ser MAJOR.MINOR.PATCH (ex.: 0.1.0)",
  ["must be a colour as #rrggbb"] = "deve ser uma cor #rrggbb",
  ["must be a non-empty array of strings"] = "deve ser uma lista de textos não vazia",
  ["must be a relative path inside the project, without . or .. components"] =
  "deve ser um caminho relativo dentro do projeto, sem componentes . ou ..",
  ["must be a string"] = "deve ser um texto",
  ["must be a table"] = "deve ser uma tabela",
  ["must be a table of strings"] = "deve ser uma tabela de textos",
  ["must be a whole number of seconds, 0 or more"] = "deve ser um número inteiro de segundos, 0 ou mais",
  ["must be a whole number, 0 or more"] = "deve ser um número inteiro, 0 ou mais",
  ["must be an array of strings"] = "deve ser um array de textos",
  ["must be luna or system"] = "deve ser luna ou system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "deve ser en, es, pt, fr, it, ro ou ca",
  ["must be speed, size or debug"] = "deve ser speed, size ou debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] = "deve seguir [a-z0-9][a-z0-9_:-]* (até 64 caracteres)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "deve casar com [a-z][a-z0-9_-]* (máximo 64 caracteres)",
  ["native module not installed: @std.{name} (missing {path})"] =
  "módulo nativo não instalado: @std.{name} (falta {path})",
  ["next steps:"] = "e depois:",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "não há Luna.toml aqui nem acima: sem caminhos, luna fmt trabalha sobre um projeto\nindique o que formatar (luna fmt src/ arquivo.lua) ou use - para stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "não há Luna.toml aqui nem acima: sem caminhos, luna lint trabalha sobre um projeto\nindique o que verificar (luna lint src/ arquivo.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "não há Luna.toml aqui nem acima: execute `luna task` dentro de um projeto (luna init cria um)",
  ["no benchmarks found"] = "nenhum benchmark",
  ["no build report"] = "sem relatório",
  ["no free port from {port} to the 20 ports after it"] = "nenhuma porta livre de {port} às 20 seguintes",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "sem arquivo de entrada nem Luna.toml neste diretório ou acima: passe um arquivo (luna build app.lua) ou crie um projeto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "sem script nem Luna.toml neste diretório ou acima: passe um arquivo (luna run --watch app.lua) ou crie um projeto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "sem script nem Luna.toml neste diretório ou acima: passe um arquivo (luna run app.lua) ou crie um projeto (luna init)",
  ["no such directory: {path}"] = "falta o diretório: {path}",
  ["no such lint or group: {name}{hint}"] = "lint ou grupo inexistente: {name}{hint}",
  ["no such source: {path}"] = "falta a fonte: {path}",
  ["no task named {name}"] = "não há tarefa {name}",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "sem tarefas: adicione uma tabela [tasks.<nome>] ao Luna.toml",
  ["no tests found"] = "nenhum teste",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require não estático: o módulo deve entrar com um require literal ou falhará ao rodar",
  ["not empty: no colors (no-color.org)"] = "não vazia: sem cores (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "nada está documentado como {name}{hint}",
  ["nothing to run"] = "nada a rodar",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] = "sem lugar para o cache: defina LUNA_CACHE_DIR (ou HOME)",
  ["one function, in the terminal"] = "uma função, no terminal",
  ["only musl is supported on linux"] = "no linux só há suporte a musl",
  ["only gnu (mingw-w64) is supported on windows"] = "no windows só há suporte a gnu (mingw-w64)",
  ["@std.{module} cannot be used on {system} yet: {reason}"] =
  "@std.{module} ainda não pode ser usado em {system}: {reason}",
  ["only some tests"] = "só alguns testes",
  ["operating system not supported yet"] = "sistema operacional ainda sem suporte",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arquitetura ou triple; repetível; padrão: o host",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binário de saída (padrão: dist/<name> num projeto, senão a entrada sem .lua no diretório atual); um só alvo",
  ["package name (default: the directory's name)"] = "nome do pacote (padrão: o do diretório)",
  ["path leaves the module: {path}"] = "o caminho sai do módulo: {path}",
  ["pattern {pattern} matches {n} files"] = "o padrão {pattern} casa com {n} arquivos",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (padrão), short (uma linha) ou json (um objeto)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "imprime um guia para agentes de IA: como usar o luna e ler a doc",
  ["print the tasks in the order they would run, and run none"] =
  "mostra as tarefas na ordem em que rodariam, sem executar nenhuma",
  ["printed {got}, expected {expected}"] = "imprimiu {got}, esperava-se {expected}",
  ["private"] = "privado",
  ["program"] = "programa",
  ["required table"] = "tabela obrigatória",
  ["restart it when a file it loaded (or Luna.toml) changes"] =
  "reinicia quando muda um arquivo que carregou (ou Luna.toml)",
  ["restarting: {what}"] = "reiniciando: {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "não reescreve nada: lista o que mudaria, sai com 1 se houver",
  ["rewrite the snapshots (test.snapshot) that differ"] = "reescreve os snapshots (test.snapshot) que diferem",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "só os testes cujo nome completo (\"grupo > teste\") casa com o padrão Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "roda os benchmarks (*_bench.lua, bench_*.lua; @std.bench) em vez dos testes, um arquivo por vez",
  ["run the examples and write the values the code gives after their -->"] =
  "executa os exemplos e escreve após o --> os valores que o código dá",
  ["run the examples of the docs (doctests); write nothing"] =
  "executa os exemplos da documentação (doctests); não escreve nada",
  ["run the examples of the docs, as luna test does"] = "executa os exemplos da documentação, como o luna test",
  ["runtime sources missing in {path}"] = "faltam as fontes do runtime em {path}",
  ["script and luna cannot both be set"] = "script e luna não podem ir juntos",
  ["searched in:"] = "procurado em:",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "serve a documentação do luna em localhost: seus guias e a referência de @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "serve o site em localhost, reconstruído e recarregado a cada mudança",
  ["show each step and each compiler command"] = "mostra cada passo e cada comando do compilador",
  ["signal {signal}"] = "sinal {signal}",
  ["since {version}"] = "desde {version}",
  ["source"] = "fonte",
  ["src/, every warning an error (for CI)"] = "src/, todo aviso como erro (para CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "iniciado pelo editor, que fala com ele por stdin e stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "falar por stdin e stdout (o padrão; os editores o adicionam)",
  ["target not installed: {triple} (missing {path})"] = "alvo não instalado: {triple} (falta {path})",
  ["task {name} failed: {how}"] = "tarefa {name} falhou: {how}",
  ["task {name}: the script {path} does not exist"] = "tarefa {name}: o script {path} não existe",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "arquivos e diretórios de teste (padrão: paths de [test], ou .)",
  ["the background's color, when the terminal does not tell it"] = "a cor do fundo, quando o terminal não a informa",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "a base do cache sem LUNA_CACHE_DIR (padrão: ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "o nome do diretório {name} não é um nome de pacote válido ([a-z][a-z0-9_-]*, máximo 64 caracteres): use --name <name>",
  ["the document changed while it was formatted"] = "o documento mudou enquanto era formatado",
  ["the example should have raised an error, and it did not"] = "o exemplo devia lançar um erro e não lançou",
  ["the file is read-only"] = "o arquivo é só leitura",
  ["the files have no directory in common besides /"] = "os arquivos não têm diretório em comum além de /",
  ["the modules of @std, in the terminal"] = "os módulos de @std, no terminal",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "a saída sobrescreveria a entrada ({path}); escolha outra com -o",
  ["the program's entry (default: the project's)"] = "a entrada do programa (padrão: a do projeto)",
  ["the project's entry, restarted on changes"] = "a entrada do projeto, reiniciada ao mudar",
  ["a program on standard input, as luna -"] = "um programa na entrada padrão, como luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "o site do projeto, em [doc] output (dist/doc)",
  ["the project, for two targets"] = "o projeto, para dois alvos",
  ["the runtime"] = "o runtime",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "o script, ou - para um programa na entrada padrão (padrão: a entrada do projeto)",
  ["the script's arguments (in `arg` and `...`)"] = "os argumentos do script (em `arg` e `...`)",
  ["the share of documented items, per module"] = "a parte de itens documentados, por módulo",
  ["the site has no page at {path}"] = "o site não tem página em {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "o idioma do sistema, a menos que haja LC_ALL ou LC_MESSAGES",
  ["the tasks to run (default: list them)"] = "as tarefas a executar (padrão: listá-las)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "o tipo do terminal: *-256color dá 256 cores, dumb nenhuma",
  ["the value is {got}, and the example expects {expected}"] = "o valor é {got} e o exemplo espera {expected}",
  ["the whole project"] = "o projeto inteiro",
  ["the width of the help when it is not a terminal"] = "a largura da ajuda quando não é um terminal",
  ["these files already exist, nothing was written:"] = "estes arquivos já existem, nada foi escrito:",
  ["timed out after {seconds} s"] = "tempo esgotado após {seconds} s",
  ["total"] = "total",
  ["truecolor or 24bit: 16 million colors"] = "truecolor ou 24bit: 16 milhões de cores",
  ["unknown @std module: {name}"] = "módulo @std desconhecido: {name}",
  ["unknown architecture: {name}"] = "arquitetura desconhecida: {name}",
  ["unknown code {code}{hint}"] = "código inválido {code}{hint}",
  ["unknown directive '{name}'"] = "diretiva desconhecida '{name}'",
  ["unknown flag {flag}"] = "opção inválida {flag}",
  ["unknown key"] = "chave inválida",
  ["unknown operating system: {name}"] = "sistema desconhecido: {name}",
  ["unknown table"] = "tabela inválida",
  ["unsupported character in the path"] = "caractere sem suporte no caminho",
  ["value"] = "valor",
  ["warn for a lint, a code or a group"] = "avisa por um lint, código ou grupo",
  ["watching {n} file"] = { one = "vigiando {n} arquivo", other = "vigiando {n} arquivos" },
  ["what to optimize for (default: speed)"] = "o que otimizar (padrão: speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "se o programa falhar, não consultar o linter sobre o erro",
  ["where (default: the current directory; created if missing)"] = "onde (padrão: o diretório atual; criado se faltar)",
  ["where --format writes (a directory; - is stdout)"] = "onde --format escreve (um diretório; - é stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] =
  "onde luna build guarda o runtime e os objetos de @std",
  ["where the compiled runtime and @std objects are kept"] = "onde ficam o runtime compilado e os objetos de @std",
  ["with --serve, the first port tried (default 4242)"] = "com --serve, a primeira porta tentada (padrão 4242)",
  ["with --watch, clear the screen before each run"] = "com --watch, limpa a tela antes de cada execução",
  ["with examples"] = "com exemplos",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "escreve os tipos ---@param e ---@return que o LuaLS infere (os caminhos: arquivos ou diretórios)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "escreva a documentação com o site aberto num navegador: recarrega ao salvar",
  ["write the types LuaLS infers into src/"] = "escreve em src/ os tipos que o LuaLS infere",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} erro(s) de lint no programa: corrija, ou use --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} aviso(s) de lint no programa: `luna lint` os mostra",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file}: uma tradução sem o seu original ({original} não existe)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file}: escrito no idioma do site ({language}); o original é {original}",
  ["{key}: must be a URL (https://…)"] = "{key}: deve ser uma URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key}: deve ser um inteiro de 1 a 10000",
  ["{key}: must be allow, warn or deny"] = "{key}: deve ser allow, warn ou deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key}: deve ser keep ou um número de espaços até 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key}: deve ser keep, fixed(N), min(N) ou max(N), N até 10000",
  ["{key}: must be one of {values}"] = "{key}: deve ser um de {values}",
  ["{key}: must be true or false"] = "{key}: deve ser true ou false",
  ["{key}: no such lint or group"] = "{key}: lint ou grupo inexistente",
  ["{name} is an internal luna module"] = "{name} é um módulo interno do luna",
  ["{name} is internal to @std.{owner}"] = "{name} é interno de @std.{owner}",
  ["{name} is not a task"] = "{name} não é uma tarefa",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} só existe dentro do luna (luna run); não pode ir num binário",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark(s) em {files} arquivo(s), {failed} falharam ({seconds} s)",
  ["{n} file"] = { one = "{n} arq.", other = "{n} arqs." },
  ["{n} file changed"] = { one = "{n} arquivo mudou", other = "{n} arquivos mudaram" },
  ["{n} module"] = { one = "{n} módulo", other = "{n} módulos" },
  ["{n} test file"] = { one = "{n} arq. teste", other = "{n} arqs. teste" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} teste(s) em {files} arquivo(s): {passed} ok, {failed} falharam{others} ({seconds} s)",
  ["{path} changed"] = "{path} mudou",
  ["{path} changed while luna formatted it: left as it is"] = "{path} mudou enquanto o luna o formatava: fica como está",
  ["{path} created"] = "{path} criado",
  ["{path} is already a project (it has a {file})"] = "{path} já é um projeto (tem um {file})",
  ["{path} is already inside the project at {project}"] = "{path} já está dentro do projeto em {project}",
  ["{path} is not a file or a directory"] = "{path} não é um arquivo nem um diretório",
  ["{path} is not luna's and says another style for: {keys}"] = "{path} não é do luna e pede outro estilo para: {keys}",
  ["{path} is not under {root}, the project of the first file"] =
  "{path} não está em {root}, o projeto do primeiro arquivo",
  ["{path} leads out of the site's directory"] = "{path} sai do diretório do site",
  ["{path} removed"] = "{path} removido",
  ["{path}: does not parse: left as it is"] = "{path}: não dá para ler: fica como está",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path}: formatado, não compilaria ou faria outra coisa: fica como está",
  ["{path}: formatting it again kept changing it: left as it is"] =
  "{path}: formatar de novo seguia mudando: fica como está",
  ["{path}: no such Lua file"] = "{path}: arquivo Lua ausente",
  ["{path}: not a directory"] = "{path}: não é um diretório",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path}: nada a documentar (um módulo é o que seu arquivo retorna)",
  ["{tool} is run by the backend, before the command line"] = "{tool} é rodado pelo backend, antes da linha de comando",
  ["task {name} is already running: {path}"] = "a tarefa {name} já está em execução: {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "os argumentos após -- precisam de uma tarefa que execute algo, não um grupo",
  ["must be one line without control characters"] = "deve ser uma só linha sem caracteres de controle",
  ["names and values cannot contain a NUL character"] = "nomes e valores não podem ter um caractere NUL",
  ["a file path has no empty, . or .. part"] = "um caminho não tem partes vazias, . ou ..",
  ["a file path is relative, as data/table.txt"] = "um caminho de arquivo é relativo, como data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "um nome de módulo: identificadores com pontos, tools.names",
  ["env needs a variable name, as env:HOME"] = "env pede um nome de variável, como env:HOME",
  ["exit code {code}"] = "saída {code}",
  ["must be a string or false"] = "deve ser um texto ou false",
  ["net takes no value"] = "net não leva valor",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "não é uma permissão: use net, run:<nome>, env:<NOME> ou read:<caminho>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read precisa de um caminho absoluto, como read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run pede um nome de programa, como run:docker",
  ["the build script {path} does not exist"] = "o script de build {path} não existe",
  ["the content of a file is a string"] = "o conteúdo de um arquivo é um texto",
  ["the module {name} is generated twice"] = "o módulo {name} é gerado duas vezes",
  ["the names luna and std are luna's"] = "os nomes luna e std são do luna",
  ["the source of a module is a string"] = "o código de um módulo é um texto",
  ["{script} ended before it finished ({how})"] = "{script} terminou antes de acabar ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ precisa de um script de build que gere arquivos (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "padrões de @build/ e das fontes não se misturam em uma chamada",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "o módulo {name} é gerado por build.lua e também é um arquivo-fonte: {path}",
  ["an environment variable's name is a string"] = "o nome de uma variável de ambiente é um texto",
  ["an input is the path of a file"] = "uma entrada é o caminho de um arquivo",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} não está disponível em build.lua, que roda em um sandbox",
  ["use build.env(name)"] = "use build.env(nome)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua não pode carregar bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "não é permitido escrever {path}: build.lua só escreve em build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "deixa build.lua baixar (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programas permitidos; sem valor: todos",
  ["variables build.lua may read; bare: any"] = "variáveis permitidas; sem valor: todas",
  ["paths build.lua may read; bare: any"] = "caminhos permitidos; sem valor: todos",
  ["give build.lua every permission"] = "dá a build.lua todas as permissões",
  ["never ask for a permission: refuse it"] = "não pede permissões: recusa",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} pede acesso de {kind} a \"{target}\".",
  ["{script} requests {kind} access."] = "{script} pede acesso de {kind}.",
  ["Requested by `{api}` at {where}."] = "Pedido por `{api}` em {where}.",
  ["Learn more at: luna --explain E1102"] = "Saiba mais: luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Rode de novo com {flag} para evitar esta pergunta.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "Permitir? [y/n/A] (y = sim; n = não, negar; A = permitir todas as permissões de {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Resposta inválida: digite y, n ou A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} precisa de acesso de {kind}{target} (E1102): passe {flag}, ou adicione \"{entry}\" a allow em [build] do Luna.toml",
  [" to {target}"] = " a {target}",
  ["archiving {what} failed (see the error above)"] = "o arquivamento de {what} falhou (veja o erro acima)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] =
  "build.cc precisa de uma tabela, como { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc: std é um nome, como c11 ou c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable precisa de uma tabela, como { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "o nome de módulo {name} é usado duas vezes em build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "o módulo nativo {name} de build.lua não carrega aqui (E1108): benchmarks e doctests não o carregam",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call}: objects é a lista que build.cc ou build.archive devolveu",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call}: o nome são letras, dígitos, _ . + e -",
  ["{call}: {field} is a list of strings"] = "{call}: {field} é uma lista de textos",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch precisa de uma tabela, como { url = \"https://…\", sha256 = \"<64 dígitos hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch aceita uma URL http, https ou file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch: extract é true, ou { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install recebe um arquivo do projeto, ou um que o script fez ou escreveu em build.out: {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run executa luna, um programa que o script fez, ou um permitido por run:<nome>",
  ["build.run takes its options as a table"] = "build.run recebe suas opções como uma tabela",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run: cwd é um diretório do projeto ou de build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "instalado {files} em {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] =
  "o arquivo de {url} tem o hash {got}, não {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] = "este projeto não tem entrada Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "este projeto não tem entrada Lua ([build] entry = false) nem build script",
  ["{program} is not on PATH"] = "{program} não está no PATH",
  ["@std.build exists only in build.lua"] = "@std.build só existe em build.lua",
  ["The program runs with your rights, outside the sandbox."] = "O programa roda com os seus direitos, fora do sandbox.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call}: a flag {flag} não é permitida (E1103): poderia ler ou escrever um arquivo",
  ["{call}: a library is a name, as m or pthread (E1103)"] =
  "{call}: uma biblioteca é um nome, como m ou pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call}: um caminho é uma string sem byte NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call}: {path} é um link, e o build.lua não escreve através de links (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call}: um modo é uma string (E1103)",
  ["a name has no control characters"] =
  "um nome não tem caracteres de controle",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "a cópia do editor do que o build.lua fez não é escrita: {path} é um link ou não um diretório",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install não escreve através de um link: {path} é um (ou não é um diretório)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "o binário não é escrito através de um link: {path} é um (ou não é um diretório)",
  ["the module name {name} clashes with {other} in build.lua"] =
  "o nome de módulo {name} conflita com {other} em build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call}: uma fonte é um arquivo C ou C++ (.c, .cc, .cpp, .cxx), nunca assembly nem um cabeçalho: {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call}: o código de {path} tem {directive}, que lê um arquivo ou cria outras diretivas (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH é um número inteiro de segundos entre 0 e {max}, não \"{value}\" (E1113)",
  ["a dependency name cannot be empty"] = "o nome não pode estar vazio",
  ["a table needs exactly one of version and commit"] = "uma tabela precisa de exatamente uma de version e commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit deve ter de 7 a 40 dígitos hexadecimais",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "deve ser uma tag de versão como v1.2.0 (ou uma tabela com commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: um nome git é <host>/<dono>/<repositório>",
  ["{name}: leave out the .git suffix"] = "{name}: tire o sufixo .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: o caminho deve ter componentes de letras, dígitos, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: escreva o nome sem esquema (github.com/dono/repo)",
  ["no version of {name} satisfies every requirement:"] = "nenhuma versão de {name} cumpre todos os requisitos:",
  ["{from} wants {requirement}"] = "{from} pede {requirement}",
  ["none"] = "nada",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} não tem versão para {requirement} (há: {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "os requisitos das dependências mudam a escolha uns dos outros",
  ["{package} gives the module {module}, a name of @std"] = "{package} dá o módulo {module}, um nome de @std",
  ["the module {module} is given by {first} and by {second}"] = "o módulo {module} é dado por {first} e por {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] do Luna.toml não pode ser editado: {why}",
  ["a git package needs a commit"] = "um pacote git precisa de um commit",
  ["invalid name"] = "nome inválido",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "está escrita inline ou com chaves com pontos; escreva uma tabela [dependencies]",
  ["line {n} has text after the value"] = "a linha {n} tem texto após o valor",
  ["line {n} is not a key and a value"] = "a linha {n} não é uma chave e um valor",
  ["line {n}: a value on one line was expected"] = "linha {n}: esperava-se um valor em uma linha",
  ["modules must be an array of strings"] = "modules deve ser um array de strings",
  ["package must be an array of tables"] = "package deve ser um array de tabelas",
  ["requires must be an array of strings"] = "requires deve ser um array de strings",
  ["the package appears twice"] = "o pacote aparece duas vezes",
  ["the table appears twice"] = "a tabela aparece duas vezes",
  ["tree must be h1: and a base64 sha256"] = "tree deve ser h1: e um sha256 em base64",
  ["version must be a string"] = "version deve ser uma string",
  ["version {version} is not one luna knows (it knows {known})"] =
  "a versão {version} o luna não conhece (conhece {known})",
  ["{file}: {problem}"] = "{file}: {problem}",
  ["{text}: expected <name> <requirement>"] = "{text}: esperava-se <nome> <requisito>",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "a árvore no cache {dir} tem hash {actual}, não {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] =
  "{path}: um nome com quebra de linha não cabe em uma árvore",
  ["{tree} is not in the cache"] = "{tree} não está no cache",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} precisa ser baixada e --offline (ou LUNA_OFFLINE=1) proíbe a rede",
  ["{url}: HTTP {status}"] = "{url}: HTTP {status}",
  ["{url}: only https is allowed"] = "{url}: só https é permitido",
  ["{url}: the archive cannot be extracted: {error}"] = "{url}: não é possível extrair o arquivo: {error}",
  ["{url}: too many redirects"] = "{url}: muitos redirecion.",
  ["{url}: {error}"] = "{url}: {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "não há commit {prefix}: com hash curto só se acham commits que uma tag ou branch aponta; use os 40 dígitos",
  ["the commit {prefix} is ambiguous"] = "o commit {prefix} é ambíguo",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} não é um host do qual o luna baixe arquivos (GitHub, GitLab, Forgejo e Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} não anuncia HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} não tem o commit {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) não está no cache e --offline (ou LUNA_OFFLINE=1) proíbe a rede",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version}: os arquivos que o host serve têm hash {actual} e o Luna.lock fixa {expected}",
  ["{name}: no such repository ({url})"] = "{name}: sem repositório ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url}: não é um repositório git (a resposta não é o protocolo HTTP inteligente do git)",
  ["a git repository at a commit"] = "um repositório git em um commit",
  ["never use the network (an error for what must be fetched)"] = "não usa a rede (erro se algo precisa ser baixado)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "não há Luna.toml aqui nem acima: execute `luna add` dentro de um projeto (luna init cria um)",
  ["note:"] = "nota:",
  ["nothing to change"] = "nada a mudar",
  ["the latest tag of a git repository"] = "a última tag de um repositório git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} não tem tags semver: fixado no branch padrão em {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} já é uma dependência (luna add {name}@latest a atualiza)",
  ["{name} is named twice"] = "{name} aparece duas vezes",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name}: a árvore dá outros módulos que os do Luna.lock ({actual} em vez de {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ precisa de uma versão, um commit ou latest",
  ["{package} already gives the module {module}"] = "{package} já dá o módulo {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} não é uma tag de versão nem um commit",
  ["not empty or 0: no network, only the cache"] = "não vazio nem 0: sem rede, só o cache",
  ["Luna.lock is not in luna's form"] = "Luna.lock não tem a forma do luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "falta a Luna.lock uma dependência do Luna.toml: execute luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Ajusta Luna.toml e Luna.lock ao código",
  ["add, remove and check what the code needs"] = "adiciona, remove e verifica o que o código precisa",
  ["and {n} more"] = "e mais {n}",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "não muda nada: lista o que mudaria e sai com 1 se algo mudaria",
  ["for CI: change nothing, fail if anything would change"] = "para CI: não muda nada, falha se algo mudaria",
  ["luna tidy would change {n} thing(s)"] = "luna tidy mudaria {n} coisa(s)",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "não há Luna.toml aqui nem acima: execute `luna tidy` dentro de um projeto (luna init cria um)",
  ["nothing requires it"] = "nada o requer",
  ["required at {place}"] = "requerido em {place}",
  ["the module {module} is required but no dependency gives it"] =
  "o módulo {module} é requerido mas nenhuma dependência o dá",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] =
  "{api} precisa de acesso {kind}{target} (E1102): passe {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "o espelho das dependências não é escrito por um link: {path} é um (ou não é um diretório)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "outro luna (processo {pid}) está alterando as dependências deste projeto; esperei {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml não é TOML válido",
  ["the result would not be valid TOML ({why})"] = "o resultado não seria TOML válido ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "o resultado não diria o que se queria (um [dependencies] dentro de uma string multilinha?)",
  ["must not contain control characters, quotes or backslashes"] =
  "não pode ter caracteres de controle, aspas nem barras invertidas",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name}: a versão, o commit ou o requisito tem um caractere que não pode ser escrito no Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "as dependências precisam de mais de {max} pacotes: o luna para de resolvê-las",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dependências parecem sem uso e nenhuma é removida: o código requer módulos com um nome que o luna não consegue ler:",
  ["kept: {names}"] = "ficam {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "o build.lua de {package} gera o módulo {module}, {why}",
  ["the project's build.lua"] = "o build.lua do projeto",
  ["a name that {who} has"] = "um nome que {who} tem",
  ["a name of @std, luna or Lua"] = "um nome de @std, luna ou Lua",
  ["which is not under a name the package owns ({names})"] = "que não está sob um nome do pacote ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS: {entry} não é host=<base http local>",
  ["{first} and {second} both generate the file {path}"] = "{first} e {second} geram o mesmo arquivo {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] =
  "não é possível atestar o espelho das dependências: {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "o cache é privado do seu usuário: {path} é um link, pertence a outra pessoa ou qualquer um pode escrever nele; corrija o dono e o modo, ou use LUNA_CACHE_DIR com um diretório seu",
  ["commit must be 40 hexadecimal digits"] = "commit deve ter 40 dígitos hex",
  ["line {n}: {name} is written twice"] = "linha {n}: {name} duplicado",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "as dependências: <host>/<caminho>, com @versão, @commit ou @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} não é <host>/<caminho>, o nome de um repositório git",
  ["a git repository, in the 1.x series"] = "um repositório git, da série 1.x",
  ["name its source: luna add <host>/<path>"] = "indique a fonte: luna add <host>/<caminho>",
  ["Add dependencies: git repositories"] = "Adiciona dependências: repositórios git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Inicia o REPL: Lua que você digita, com os resultados",
  ["interrupted"] =
  "interrompido",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "histórico não escrito: as entradas desta sessão se perdem ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help para ajuda",
  ["search"] =
  "busca",
  ["no match"] =
  "nenhum",
  ["{usage} needs an argument"] =
  "{usage} precisa de argumento",
  ["{name} is not loaded"] =
  "{name} não carregado",
  ["no module is loaded from the project"] =
  "nenhum módulo do projeto está carregado",
  ["reloaded: {names}"] =
  "recarga: {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "os módulos nativos do build.lua não podem ser requeridos no REPL ({names}): luna não carrega objetos compartilhados",
  ["no welcome and no goodbye"] =
  "sem boas-vindas nem despedida",
  ["(error without a message)"] =
  "(erro sem mensagem)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "interrompe uma entrada após tantos segundos (padrão: sem limite)",
  ["July 20, 1969 A.D."] =
  "20 jul. 1969 d.C.",
  ["Here Men from the Planet Earth"] =
  "Aqui homens do planeta Terra",
  ["First set Foot upon the Moon"] =
  "pisaram pela primeira vez a Lua",
  ["We came in Peace for all Mankind"] =
  "Viemos em paz por toda a humanidade",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help para ajuda · Ctrl-D para sair",
  ["{years} years ago today"] =
  "há {years} anos, hoje",
  ["Mission complete. Safe travels, astronaut."] =
  "Missão cumprida. Boa viagem, astronauta.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, tivemos um problema. Boa viagem, astronauta.",
  ["Keys"] =
  "Teclas",
  ["move along the line"] =
  "mover na linha",
  ["move by word"] =
  "por palavra",
  ["cut a word, to the start, to the end"] =
  "corta palavra, ao início, ao fim",
  ["paste what was cut"] =
  "cola o que foi cortado",
  ["add a line"] =
  "linha nova",
  ["complete"] =
  "completa",
  ["history that starts with what is typed"] =
  "histórico que começa pelo digitado",
  ["search the history"] =
  "busca no histórico",
  ["clear the screen"] =
  "limpa a tela",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "limpa a entrada, para o que roda, ou sai numa linha vazia",
  ["quit on an empty line"] =
  "sai com a linha vazia",
  ["Commands"] =
  "Comandos",
  ["this help"] =
  "esta ajuda",
  ["the documentation of a name"] =
  "a documentação de um nome",
  ["run a file in the session"] =
  "executa um arquivo na sessão",
  ["forget a module, or every project module"] =
  "esquece um módulo, ou todos os do projeto",
  ["a new session"] =
  "uma sessão nova",
  ["quit"] =
  "sai",
  ["a host serves this project already"] =
  "um host já serve este projeto",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Adiciona bibliotecas do lado do luna ao projeto da ponte (luna add)",
  ["added [bridge] to {path}"] =
  "[bridge] adicionado a {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compila um binário do luna só com o que a ponte usa",
  ["built {path} ({count} @std modules)"] =
  "compilado {path} ({count} módulos @std)",
  ["kept {path} as is"] =
  "{path} intacto",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "não há Luna.toml neste diretório nem acima: execute antes `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "recarrega os módulos do lado do luna ao mudarem e registra cada chamada",
  ["run in the background (the log is in the host's directory)"] =
  "roda em segundo plano (o log fica no diretório do host)",
  ["Run luna beside an engine that embeds Lua"] =
  "Executa o luna ao lado de um motor que embute Lua",
  ["Run the host for the project in the current directory"] =
  "Executa o host do projeto do diretório atual",
  ["the build for {target} failed"] =
  "a compilação para {target} falhou",
  ["the dependencies, as luna add takes them"] =
  "as dependências, como o luna add as recebe",
  ["the engine's project (default: the current directory)"] =
  "o projeto do motor (padrão: o diretório atual)",
  ["the host did not start: {message} (its log: {log})"] =
  "o host não iniciou: {message} (seu log: {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "o SDK, [bridge] e bridge/ em game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "o alvo, repetível (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Escreve o SDK no projeto de um motor",
  ["wrote {path}"] =
  "escrito {path}",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (padrão), grouped, dot, json, svg ou treemap (o que cada módulo acrescenta)",
  ["for svg: down (default), right or radial"] = "para svg: down (padrão), right ou radial",
  ["for svg: box (default) or dot"] = "para svg: box (padrão) ou dot",
  ["write there (default: standard output)"] = "escreve ali (padrão: a saída padrão)",
  ["expand @std: its modules, internal parts and native cores"] =
  "expande @std: seus módulos, partes internas e núcleos nativos",
  ["the packages of Luna.lock, not the modules"] = "os pacotes do Luna.lock, não os módulos",
  ["what each module adds to a binary, and what removing it saves"] =
  "o que cada módulo acrescenta a um binário, e o que remover poupa",
  ["for --sizes: os/arch (default: the host)"] = "para --sizes: os/arch (padrão: o host)",
  ["for --sizes: what to optimize for (default: speed)"] = "para --sizes: o que otimizar (padrão: speed)",
  ["only what a module depends on and what uses it"] = "só do que um módulo depende e o que o usa",
  ["cut the tree at N levels"] = "corta a árvore em N níveis",
  ["the project's modules as a tree"] = "os módulos do projeto como árvore",
  ["a picture of the modules"] = "uma imagem dos módulos",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "O grafo vem dos require literais que o luna build acha no bytecode; nada é executado.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} não está no grafo deste programa (as partes de @std aparecem com --std)",
  ["--layout and --style are for --format svg"] = "--layout e --style são para --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps mostra os pacotes: não aceita arquivo, --sizes, --focus, --std nem --depth",
  ["--deps is shown as tree, dot or json"] = "--deps é mostrado como tree, dot ou json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} escreve uma imagem: use -o <arquivo> ou redirecione a saída",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps precisa de um projeto: não há Luna.toml neste diretório nem acima",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "sem arquivo de entrada nem Luna.toml neste diretório ou acima: passe um arquivo (luna graph app.lua) ou crie um projeto (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "este projeto não tem entrada Lua ([build] entry = false): passe um arquivo (luna graph src/app.lua)",
  ["no dependencies"] = "sem dependências",
  ["modules"] = "módulos",
  ["cycles"] = "ciclos",
  ["runtime (the Lua VM): {size}"] = "runtime (a VM do Lua): {size}",
  ["modules: {size}"] = "módulos: {size}",
  ["depends on"] = "depende de",
  ["nothing"] = "nada",
  ["project"] = "projeto",
  ["packages"] = "pacotes",
  ["what each module adds to a binary"] = "o que cada módulo acrescenta a um binário",
  ["line {n}"] = "linha {n}",
  ["As a tree"] = "Como árvore",
  ["write failed: {error}"] = "não escreveu: {error}",
  ["own size"] = "tamanho",
  ["if removed"] = "ao remover",
  ["The module graph"] = "Grafo de módulos",
  ["non-literal requires"] = "require não literais",
  ["what each module, @std's too, adds to a binary"] = "o que cada módulo, @std incluso, acrescenta ao binário",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Mostra os módulos: árvore, imagem, DOT ou JSON",
  ["used by"] = "usado por",
  ["built {name} in {seconds} s"] = "feito {name} em {seconds} s",
  ["built {made}"] = "feito {made}",
  ["in {into}"] = "em {into}",
  ["{n} target"] = { one = "{n} alvo", other = "{n} alvos" },
  ["{n} object"] = { one = "{n} objeto", other = "{n} objetos" },
  ["build.summary takes a table with at least made = \"…\""] =
  "build.summary recebe uma tabela com ao menos made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary: message nomeia {name}, que não é um campo",
  ["resolve"] = "resolver",
  ["compile"] = "compilar",
  ["link"] = "ligar",
  ["compile runtime"] = "compilar runtime",
  ["compile {module} ◆"] = "compilar {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary: {field} não pode ser vazio",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary: {field} deve ser um número inteiro (0 ou mais)",
  ["build.summary: {field} must be text"] = "build.summary: {field} deve ser texto",
  ["build.summary: {field} is not a field"] = "build.summary: {field} não é um campo",
  ["build.summary is called once"] = "build.summary: uma só chamada",
  ["generated"] = "gerado",
  ["not fetched"] = "não baixado",
  ["some dependencies are not fetched: luna tidy fetches them"] = "há dependências não baixadas: luna tidy as baixa",
  ["not in Luna.lock"] = "fora de Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} é um módulo do programa: -o sobrescreveria seu código",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t e -O são para --sizes (e --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml tem [dependencies] mas não há Luna.lock: execute luna tidy para resolvê-las e fixá-las",
  ["a module name may only hold letters, digits, _, . and -"] = "um nome de módulo só aceita letras, dígitos, _, . e -",
}
