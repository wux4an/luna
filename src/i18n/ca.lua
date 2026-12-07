-- luna in Catalan: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- llegeix un programa de l'entrada estàndard, i és un terminal: passa-li un programa per una canonada, o usa luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e necessita el codi a executar: luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "executa codi Lua de la línia d'ordres (`luna -` el llegeix de stdin): luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (potser {name}?)",
  ["(an empty git repository)"] = "(un repositori git buit)",
  [", {n} skipped"] = ", {n} omesos",
  [", {n} todo"] = ", {n} pend.",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check i --fix necessiten un projecte (un Luna.toml aquí o a sobre)",
  ["--clear needs --watch"] = "--clear requereix --watch",
  ["--watch cannot watch standard input"] = "--watch no vigila l'entrada estàndard",
  ["--port needs --serve"] = "--port necessita --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o vol un sol objectiu ({n} donats): amb diversos, cada binari és <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 fitxers alhora, 10 s cadascun",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Un runtime de Lua 5.1 i el seu toolchain en un sol binari estàtic.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Un nom és del projecte, després de @std; cal un projecte. Fitxers i @std funcionen a qualsevol lloc. Vegeu internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Demana'n un: `luna doc <nom>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Demana'n un: `luna doc @std.fs.read`. Tota la documentació de luna, com a lloc: `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilador de C (driver de Clang)",
  ["C++ compiler"] = "Compilador C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Revisa el codi Lua: errors i estil (com Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compila un programa Lua, o el projecte, en executables estàtics",
  ["Contents"] = "Contingut",
  ["Contents of this page"] = "En aquesta pàgina",
  ["Copy and transform object files"] = "Copia i transforma fitxers objecte",
  ["Create a project (Luna.toml, src/, tests/)"] = "Crea un projecte (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Crea i modifica biblioteques estàtiques",
  ["Deprecated"] = "Obsolet",
  ["Description"] = "Descripció",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "Els diagnòstics són els de luna lint (codis, nivells, el [lint] de Luna.toml) i el format, el de luna fmt. Vegeu docs/start/editors.md per a cada editor.",
  ["Display the structure of an ELF file"] = "Mostra l'estructura d'un fitxer ELF",
  ["Make Windows import libraries"] = "Crea biblioteques d'importació",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documenta el projecte des del seu Lua anotat (o mostra un nom)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Eines integrades (mateixos arguments que les seves parelles LLVM/binutils)",
  ["Errors"] = "Errors",
  ["Every documented name"] = "Noms documentats",
  ["Existing files are never overwritten."] = "Mai sobreescriu fitxers existents.",
  ["Extends {types}"] = "Estén {types}",
  ["Fields"] = "Camps",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] = "Formata codi Lua a l'estil de luna ([fmt] de Luna.toml)",
  ["Found in the code"] = "Al codi",
  ["Functions"] = "Funcions",
  ["Generate the index of a static library"] = "Genera l'índex d'una biblioteca estàtica",
  ["Guides"] = "Guies",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "En un directori cerca test_*.lua i *_test.lua, de manera recursiva i sense entrar als directoris ocults; un fitxer donat explícitament s'executa encara que no coincideixi. Cada fitxer s'executa en el seu procés, com amb `luna run`.",
  ["Index"] = "Índex",
  ["Language"] = "Llengua",
  ["List the symbols of an object file"] = "Llista els símbols d'un fitxer objecte",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS no ha acabat en {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS ha fallat (codi {code}): {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS no és instal·lat a {path} (compileu luna amb xmake)",
  ["LuaLS's report cannot be read: {message}"] = "l'informe de LuaLS no es llegeix: {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, un fitxer per mòdul, a [doc] output",
  ["Mentioned in:"] = "Esmentat a:",
  ["Menu"] = "Menú",
  ["Metamethods"] = "Metamètodes",
  ["Methods"] = "Mètodes",
  ["Modules"] = "Mòduls",
  ["Nothing matches the search."] = "Res no coincideix amb la cerca.",
  ["Nothing to document here yet."] = "Encara no hi ha res a documentar.",
  ["Operators"] = "Operadors",
  ["Other"] = "Altres",
  ["Parameter"] = "Paràmetre",
  ["Parameters"] = "Paràmetres",
  ["Programs"] = "Programes",
  ["Re-exports"] = "Reexportats",
  ["Remove symbols and debug information"] = "Treu símbols i informació de depuració",
  ["Returns"] = "Retorna",
  ["Returns nil, a message and a code."] = "Retorna nil, un missatge i un codi.",
  ["Returns nil, a message and a code: {codes}."] = "Retorna nil, un missatge i un codi: {codes}.",
  ["Run a Lua script, or the project's entry"] = "Executa un script Lua, o l'entrada del projecte",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Executa les tasques del projecte ([tasks] de Luna.toml)",
  ["Run the tests (@std.test)"] = "Executa les proves (@std.test)",
  ["Search"] = "Cerca",
  ["Search names, text or signatures (string -> integer)"] = "Cerca noms, text o signatures (string -> integer)",
  ["Search the documentation"] = "Cerca a la documentació",
  ["See also: {names}"] = "Vegeu també: {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Servir els editors: LuaLS amb els lints i l'estil de luna",
  ["Show the version (also -V, --version)"] = "Mostra la versió (també -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "mostra tots els camps del build: commit, Lua, LLVM, target",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Calleu un lloc amb un comentari: ---@diagnostic disable-next-line: <name>. Els nivells del projecte van a [lint.levels] de Luna.toml.",
  ["Site"] = "Lloc",
  ["Skip to the content"] = "Ves al contingut",
  ["Switch to the dark theme"] = "Canvia al tema fosc",
  ["Switch to the light theme"] = "Canvia al tema clar",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "Les eines integrades també responen al seu propi nom: amb un enllaç `cc -> luna`, `cc hello.c` és el mateix que `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "La cerca necessita JavaScript; l'índex llista tots els noms.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "L'estil és el de luna (2 espais, 120 columnes, cometes dobles) amb [fmt] de Luna.toml a sobre: qualsevol opció del formatador, pel nom. Vegeu internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Aquesta pàgina encara no s'ha traduït.",
  ["Type"] = "Tipus",
  ["Types"] = "Tipus",
  ["Values"] = "Valors",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Sense fitxer d'entrada, compila el projecte (el Luna.toml més proper cap amunt): entrada, directori de sortida, optimització i objectius surten de la secció [build], i les opcions els substitueixen.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}): `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` és als Topics de {module}, que no té aquest element",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` és privat: la documentació d'un element públic l'enllaça, i no té pàgina",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` no anomena res que conegui la documentació del projecte o de @std",
  ["a file, in the terminal (in a project or not)"] = "un fitxer, al terminal (en un projecte o no)",
  ["a message has a bad Content-Length: {value}"] = "un missatge té un Content-Length invàlid: {value}",
  ["a message has no Content-Length header"] = "un missatge no té capçalera Content-Length",
  ["a message's header is too long"] = "capçalera de missatge massa llarga",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "un nom (greet.hello, User:greeting, @std.fs.read), @std (els seus mòduls) o fitxers Lua",
  ["a name of @std"] = "un nom de @std",
  ["a project in ./hello"] = "un projecte a ./hello",
  ["a script and its arguments"] = "un script i els seus arguments",
  ["a small binary of app.lua"] = "un binari petit d'app.lua",
  ["a task, after its depends"] = "tasca, després dels depends",
  ["a task, with arguments for it"] = "una tasca, amb arguments per a ella",
  ["alias"] = "àlies",
  ["allow (silence) a lint, a code or a group"] = "permet (calla) un lint, un codi o un grup",
  ["also what is private (_name, ---@private, ---@package)"] = "també el que és privat (_nom, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] =
  "aplica els arranjaments segurs, després informa del que queda",
  ["arguments after -- need exactly one task name"] = "arguments després de -- demanen una sola tasca",
  ["cannot read {path}"] = "no es llegeix {path}",
  ["class"] = "classe",
  ["code {code}"] = "codi {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "colors fins sense terminal (0-3: cap, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] = "ha fallat la compilació de {what}: {file} (vegeu l'error)",
  ["copy as Markdown"] = "copia com a Markdown",
  ["copy the link"] = "copia l'enllaç",
  ["created project {name} in the current directory"] = "projecte {name} creat al directori actual",
  ["created project {name} in {path}"] = "projecte {name} creat a {path}",
  ["dependency cycle: {path}"] = "cicle a depends: {path}",
  ["do not ask the linter about the failures"] = "no consultar el linter sobre les fallades",
  ["do not create a git repository"] = "no creïs cap repositori git",
  ["do not lint the program before compiling it"] = "no revisar el programa abans de compilar-lo",
  ["docs from {type}"] = "docs de {type}",
  ["documented"] = "documentat",
  ["does not exist: {path}"] = "no existeix: {path}",
  ["embedded: {files}, {size}"] = "incrustats: {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "ha sortit amb codi {code}",
  ["exited with {how}"] = "ha sortit amb {how}",
  ["exited without reporting ({how})"] = "ha sortit sense informar ({how})",
  ["expected an error ({text}), but there was none"] = "s'esperava un error ({text}), no n'hi ha hagut",
  ["expected an error with {text}, got {got}"] = "s'esperava un error amb {text}, ha arribat {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] = "explica un codi d'error, avís o lint (E0101, L2050)",
  ["failures:"] = "errors:",
  ["field"] = "camp",
  ["files and directories (default: the project)"] = "fitxers i directoris (per defecte: el projecte)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "fitxers i directoris (per defecte: el projecte); - formata stdin a stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] = "fitxers en paral·lel (defecte: jobs de [test], o nuclis)",
  ["fix what can be fixed safely"] = "corregeix el que és segur",
  ["for CI: exit 1 when a file is not formatted"] = "per a CI: surt amb 1 si un fitxer no està formatat",
  ["found by the linter: {code} {name}: {message}"] = "trobat pel linter: {code} {name}: {message}",
  ["from {type}"] = "de {type}",
  ["function"] = "funció",
  ["guide"] = "guia",
  ["has nothing to run: set script, luna or depends"] = "no executa res: indica script, luna o depends",
  ["how much of the public API has docs and examples, per module"] =
  "quant de l'API pública té documentació i exemples, per mòdul",
  ["invalid define '{define}'"] = "define no vàlid '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nom de paquet no vàlid {name}: ha de seguir [a-z][a-z0-9_-]* (com a màxim 64 caràcters)",
  ["invalid pattern {pattern}"] = "patró no vàlid {pattern}",
  ["invalid target: {target}"] = "objectiu no vàlid: {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "el seu format de bytecode Lua ({bits} bits, {endian}-endian) difereix de l'amfitrió; objectiu encara no suportat",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "continuar: després del primer cop, repeteix les proves que carreguen un fitxer canviat (i les noves)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "mata un fitxer després d'aquests segons, 0 = mai (per defecte: timeout de [test], o 60)",
  ["killed by signal {signal}"] = "mort pel senyal {signal}",
  ["link failed (see the error above)"] = "ha fallat l'enllaç (vegeu l'error)",
  ["linking {what} failed (see the error above)"] = "ha fallat l'enllaç de {what} (vegeu l'error)",
  ["list every lint: code, name, group, default level"] = "llista cada lint: codi, nom, grup, nivell",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std respon al terminal i no escriu cap lloc; per a la documentació de luna com a lloc, usa luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc necessita un projecte aquí (un Luna.toml aquí o per sobre); fitxers i @std van a tot arreu",
  ["luna doc serves localhost only"] = "luna doc només serveix localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc accepta fitxers Lua, o un nom; no tots dos, ni diversos noms",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc: servint el lloc a http://localhost:{port}/ (Ctrl-C l'atura)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc: {count} anotació(ns) escrita(es) a {files} fitxer(s); en queden {left} (sense tipus inferit)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc: {count} valor(s) d'exemple reescrits",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc: {count} fitxer(s) a {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc: {count} pàgina(es) a {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt canviaria aquest fitxer des d'aquesta línia",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt: {changed} de {total} fitxer(s) formatat(s)",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt: {changed} de {total} fitxer(s) canviaria(n)",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint: {count} arranjament(s) en {files} fitxer(s)",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint: {errors} error(s), {warnings} avís(os) en {files} fitxer(s)",
  ["luna lsp: LuaLS stopped; restart the language server"] =
  "luna lsp: LuaLS s'ha aturat; reinicia el servidor de llenguatge",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp: Luna.toml: {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "la documentació de luna no és instal·lada a {dir}; executa xmake per construir-la",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "idioma de luna: en, es, pt, fr, it, ro, ca (defecte: LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna: aplicar la correcció de {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna: el recorregut per la documentació de luna és a http://localhost:{port}/ (Ctrl-C l'atura)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "fa error d'un lint, codi o grup (-D warnings: tot avís)",
  ["md (one file per module and type) or json (the model)"] = "md (un fitxer per mòdul i tipus) o json (el model)",
  ["method"] = "mètode",
  ["module"] = "mòdul",
  ["module not found: {name}"] = "mòdul no trobat: {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "ha de ser MAJOR.MINOR.PATCH (p. ex. 0.1.0)",
  ["must be a colour as #rrggbb"] = "ha de ser un color #rrggbb",
  ["must be a non-empty array of strings"] = "ha de ser una llista de textos no buida",
  ["must be a relative path inside the project, without . or .. components"] =
  "ha de ser un camí relatiu dins del projecte, sense components . ni ..",
  ["must be a string"] = "ha de ser un text",
  ["must be a table"] = "ha de ser una taula",
  ["must be a table of strings"] = "ha de ser una taula de textos",
  ["must be a whole number of seconds, 0 or more"] = "ha de ser un nombre enter de segons, 0 o més",
  ["must be a whole number, 0 or more"] = "ha de ser un nombre enter, 0 o més",
  ["must be an array of strings"] = "ha de ser un array de textos",
  ["must be luna or system"] = "ha de ser luna o system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "ha de ser en, es, pt, fr, it, ro o ca",
  ["must be speed, size or debug"] = "ha de ser speed, size o debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] =
  "ha de complir [a-z0-9][a-z0-9_:-]* (fins a 64 caràcters)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "ha de seguir [a-z][a-z0-9_-]* (màxim 64 caràcters)",
  ["native module not installed: @std.{name} (missing {path})"] = "mòdul natiu no instal·lat: @std.{name} (falta {path})",
  ["next steps:"] = "i després:",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "no hi ha Luna.toml aquí ni a dalt: sense camins, luna fmt treballa sobre un projecte\nindica què formatar (luna fmt src/ fitxer.lua) o usa - per a stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "no hi ha Luna.toml aquí ni a dalt: sense camins, luna lint treballa sobre un projecte\nindica què revisar (luna lint src/ fitxer.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "cap Luna.toml aquí ni a sobre: executa `luna task` dins d'un projecte (luna init en crea un)",
  ["no benchmarks found"] = "cap benchmark",
  ["no build report"] = "sense informe",
  ["no free port from {port} to the 20 ports after it"] = "cap port lliure de {port} als 20 següents",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "cap fitxer d'entrada ni Luna.toml aquí ni a sobre: passeu un fitxer (luna build app.lua) o creeu un projecte (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "cap script ni Luna.toml aquí ni a sobre: passeu un fitxer (luna run --watch app.lua) o creeu un projecte (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "cap script ni Luna.toml aquí ni a sobre: passeu un fitxer (luna run app.lua) o creeu un projecte (luna init)",
  ["no such directory: {path}"] = "directori absent: {path}",
  ["no such lint or group: {name}{hint}"] = "no existeix el lint o grup: {name}{hint}",
  ["no such source: {path}"] = "font absent: {path}",
  ["no task named {name}"] = "tasca {name} inexistent",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "cap tasca: afegeix una taula [tasks.<nom>] a Luna.toml",
  ["no tests found"] = "cap prova",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require no estàtic: el mòdul s'ha d'incloure amb un require literal o fallarà en executar-se",
  ["not empty: no colors (no-color.org)"] = "no buida: sense colors (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "res no està documentat com {name}{hint}",
  ["nothing to run"] = "res a executar",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] =
  "no hi ha on posar la memòria cau: definiu LUNA_CACHE_DIR (o HOME)",
  ["one function, in the terminal"] = "una funció, al terminal",
  ["only musl is supported on linux"] = "a linux només es suporta musl",
  ["only gnu (mingw-w64) is supported on windows"] = "a windows només es suporta gnu (mingw-w64)",
  ["@std.{module} cannot be used on {system} yet: {reason}"] = "@std.{module} encara no es pot usar a {system}: {reason}",
  ["only some tests"] = "algunes proves",
  ["operating system not supported yet"] = "sistema operatiu encara no suportat",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arquitectura o triple; repetible; per defecte: l'amfitrió",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binari de sortida (per defecte: dist/<name> en un projecte, si no l'entrada sense .lua al directori actual); un sol objectiu",
  ["package name (default: the directory's name)"] = "nom del paquet (per defecte: el del directori)",
  ["path leaves the module: {path}"] = "el camí surt del mòdul: {path}",
  ["pattern {pattern} matches {n} files"] = "patró {pattern}: {n} fitxers",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (per defecte), short (una línia) o json (un objecte)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "imprimeix una guia per a agents d'IA: com usar luna i llegir els docs",
  ["print the tasks in the order they would run, and run none"] =
  "mostra les tasques en l'ordre en què s'executarien, sense executar-ne",
  ["printed {got}, expected {expected}"] = "ha imprès {got}, s'esperava {expected}",
  ["private"] = "privat",
  ["program"] = "programa",
  ["required table"] = "taula obligatòria",
  ["restart it when a file it loaded (or Luna.toml) changes"] = "el reinicia si canvia un fitxer carregat (o Luna.toml)",
  ["restarting: {what}"] = "reiniciant: {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "no reescriu res: llista el que canviaria, surt amb 1 si cal",
  ["rewrite the snapshots (test.snapshot) that differ"] = "reescriu les snapshots (test.snapshot) diferents",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "només les proves amb nom complet (\"grup > prova\") que segueix el patró Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "executa els benchmarks (*_bench.lua, bench_*.lua; @std.bench) en lloc de les proves, un fitxer cada cop",
  ["run the examples and write the values the code gives after their -->"] =
  "executa els exemples i escriu després del --> els valors que dona el codi",
  ["run the examples of the docs (doctests); write nothing"] =
  "executa els exemples de la documentació (doctests); no escriu res",
  ["run the examples of the docs, as luna test does"] = "executa els exemples de la documentació, com luna test",
  ["runtime sources missing in {path}"] = "falten les fonts del runtime a {path}",
  ["script and luna cannot both be set"] = "script i luna no poden anar junts",
  ["searched in:"] = "cercat a:",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "serveix la documentació de luna a localhost: les seves guies i la referència de @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "serveix el lloc a localhost, refet i recarregat a cada canvi",
  ["show each step and each compiler command"] = "mostra cada pas i cada ordre del compilador",
  ["signal {signal}"] = "senyal {signal}",
  ["since {version}"] = "des de {version}",
  ["source"] = "font",
  ["src/, every warning an error (for CI)"] = "src/, tot avís com a error (per a CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "l'inicia l'editor, que hi parla per stdin i stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "parlar per stdin i stdout (per defecte; els editors l'afegeixen)",
  ["target not installed: {triple} (missing {path})"] = "objectiu no instal·lat: {triple} (falta {path})",
  ["task {name} failed: {how}"] = "tasca {name} falla: {how}",
  ["task {name}: the script {path} does not exist"] = "tasca {name}: l'script {path} no existeix",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "fitxers i directoris de prova (per defecte: paths de [test], o .)",
  ["the background's color, when the terminal does not tell it"] = "el color del fons, quan el terminal no el diu",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "la base de la cau sense LUNA_CACHE_DIR (per defecte: ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "el nom del directori {name} no és un nom de paquet vàlid ([a-z][a-z0-9_-]*, màxim 64 caràcters): feu servir --name <name>",
  ["the document changed while it was formatted"] = "el document ha canviat mentre es formatava",
  ["the example should have raised an error, and it did not"] = "l'exemple havia de llançar un error i no ho ha fet",
  ["the file is read-only"] = "el fitxer és només lectura",
  ["the files have no directory in common besides /"] = "els fitxers no tenen en comú més directori que /",
  ["the modules of @std, in the terminal"] = "els mòduls de @std, al terminal",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "la sortida sobreescriuria l'entrada ({path}); trieu-ne una altra amb -o",
  ["the program's entry (default: the project's)"] = "l'entrada del programa (per defecte: la del projecte)",
  ["the project's entry, restarted on changes"] = "l'entrada del projecte, reiniciada en canviar",
  ["a program on standard input, as luna -"] = "un programa a l'entrada estàndard, com luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "el lloc del projecte, a [doc] output (dist/doc)",
  ["the project, for two targets"] = "el projecte, per a dos objectius",
  ["the runtime"] = "el runtime",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "el script, o - per a un programa a l'entrada estàndard (per defecte: l'entrada del projecte)",
  ["the script's arguments (in `arg` and `...`)"] = "els arguments del script (a `arg` i `...`)",
  ["the share of documented items, per module"] = "la part d'elements documentats, per mòdul",
  ["the site has no page at {path}"] = "el lloc no té cap pàgina a {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "l'idioma del sistema, llevat que hi hagi LC_ALL o LC_MESSAGES",
  ["the tasks to run (default: list them)"] = "tasques a executar (per defecte: llistar)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "el tipus de terminal: *-256color dona 256 colors, dumb cap",
  ["the value is {got}, and the example expects {expected}"] = "el valor és {got} i l'exemple espera {expected}",
  ["the whole project"] = "tot el projecte",
  ["the width of the help when it is not a terminal"] = "l'amplada de l'ajuda quan no és un terminal",
  ["these files already exist, nothing was written:"] = "aquests fitxers ja existeixen, no s'ha escrit res:",
  ["timed out after {seconds} s"] = "temps esgotat: {seconds} s",
  ["total"] = "total",
  ["truecolor or 24bit: 16 million colors"] = "truecolor o 24bit: 16 milions de colors",
  ["unknown @std module: {name}"] = "mòdul de @std desconegut: {name}",
  ["unknown architecture: {name}"] = "arquitectura desconeguda: {name}",
  ["unknown code {code}{hint}"] = "codi desconegut {code}{hint}",
  ["unknown directive '{name}'"] = "directiva desconeguda '{name}'",
  ["unknown flag {flag}"] = "opció no vàlida {flag}",
  ["unknown key"] = "clau no vàlida",
  ["unknown operating system: {name}"] = "sistema operatiu desconegut: {name}",
  ["unknown table"] = "taula no vàlida",
  ["unsupported character in the path"] = "caràcter no suportat al camí",
  ["value"] = "valor",
  ["warn for a lint, a code or a group"] = "avisa per un lint, un codi o un grup",
  ["watching {n} file"] = { one = "vigilant {n} fitxer", other = "vigilant {n} fitxers" },
  ["what to optimize for (default: speed)"] = "què optimitzar (per defecte: speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "si el programa falla, no consultar el linter sobre l'error",
  ["where (default: the current directory; created if missing)"] =
  "on (per defecte: el directori actual; es crea si falta)",
  ["where --format writes (a directory; - is stdout)"] = "on escriu --format (un directori; - és stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] =
  "on luna build desa el runtime compilat i els objectes de @std",
  ["where the compiled runtime and @std objects are kept"] = "on es desen el runtime compilat i els objectes de @std",
  ["with --serve, the first port tried (default 4242)"] = "amb --serve, el primer port provat (per defecte 4242)",
  ["with --watch, clear the screen before each run"] = "amb --watch, neteja la pantalla abans de cada execució",
  ["with examples"] = "amb exemples",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "escriu els tipus ---@param i ---@return que LuaLS infereix (els camins: fitxers o directoris)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "escriu la documentació amb el lloc obert en un navegador: es recarrega en desar",
  ["write the types LuaLS infers into src/"] = "escriu a src/ els tipus que LuaLS infereix",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} error(s) de lint al programa: corregeix-los, o --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} avís(os) de lint al programa: `luna lint` els mostra",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file}: una traducció sense el seu original ({original} no existeix)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file}: escrit en l'idioma del lloc ({language}); l'original és {original}",
  ["{key}: must be a URL (https://…)"] = "{key}: ha de ser una URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key}: ha de ser un enter d'1 a 10000",
  ["{key}: must be allow, warn or deny"] = "{key}: ha de ser allow, warn o deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key}: ha de ser keep o un nombre d'espais fins a 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key}: ha de ser keep, fixed(N), min(N) o max(N), N fins a 10000",
  ["{key}: must be one of {values}"] = "{key}: ha de ser un de {values}",
  ["{key}: must be true or false"] = "{key}: ha de ser true o false",
  ["{key}: no such lint or group"] = "{key}: no existeix el lint o grup",
  ["{name} is an internal luna module"] = "{name} és un mòdul intern de luna",
  ["{name} is internal to @std.{owner}"] = "{name} és intern de @std.{owner}",
  ["{name} is not a task"] = "{name} no és una tasca",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} només existeix dins de luna (luna run); no pot anar en un binari",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark(s) en {files} fitxer(s), {failed} fallits ({seconds} s)",
  ["{n} file"] = { one = "{n} fitxer", other = "{n} fitxers" },
  ["{n} file changed"] = { one = "{n} fitxer canviat", other = "{n} fitxers canviats" },
  ["{n} module"] = { one = "{n} mòdul", other = "{n} mòduls" },
  ["{n} test file"] = { one = "{n} fitx. prova", other = "{n} fitx. prova" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} prova(es) en {files} fitxer(s): {passed} bé, {failed} malament{others} ({seconds} s)",
  ["{path} changed"] = "{path} canvià",
  ["{path} changed while luna formatted it: left as it is"] =
  "{path} ha canviat mentre luna el formatava: queda tal com és",
  ["{path} created"] = "{path} creat",
  ["{path} is already a project (it has a {file})"] = "{path} ja és un projecte (té un {file})",
  ["{path} is already inside the project at {project}"] = "{path} ja és dins del projecte a {project}",
  ["{path} is not a file or a directory"] = "{path} no és un fitxer ni un directori",
  ["{path} is not luna's and says another style for: {keys}"] =
  "{path} no és de luna i demana un altre estil per a: {keys}",
  ["{path} is not under {root}, the project of the first file"] =
  "{path} no és sota {root}, el projecte del primer fitxer",
  ["{path} leads out of the site's directory"] = "{path} surt del directori del lloc",
  ["{path} removed"] = "{path} esborrat",
  ["{path}: does not parse: left as it is"] = "{path}: no es pot llegir: queda tal com és",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path}: formatat, no compilaria o faria una altra cosa: queda tal com és",
  ["{path}: formatting it again kept changing it: left as it is"] =
  "{path}: formatar-lo de nou el seguia canviant: queda tal com és",
  ["{path}: no such Lua file"] = "{path}: fitxer Lua no trobat",
  ["{path}: not a directory"] = "{path}: no és un directori",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path}: res a documentar (un mòdul és el que retorna el seu fitxer)",
  ["{tool} is run by the backend, before the command line"] = "{tool} l'executa el backend, abans de la línia d'ordres",
  ["task {name} is already running: {path}"] = "la tasca {name} ja s'està executant: {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "els arguments després de -- demanen una tasca que executi, no un grup",
  ["must be one line without control characters"] = "ha de ser una sola línia sense caràcters de control",
  ["names and values cannot contain a NUL character"] = "noms i valors no poden portar un caràcter NUL",
  ["a file path has no empty, . or .. part"] = "un camí no té parts buides, . ni ..",
  ["a file path is relative, as data/table.txt"] = "un camí de fitxer és relatiu, com data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "un nom de mòdul són identificadors amb punts, com tools.names",
  ["env needs a variable name, as env:HOME"] = "env necessita un nom de variable, com env:HOME",
  ["exit code {code}"] = "sortida {code}",
  ["must be a string or false"] = "ha de ser un text o false",
  ["net takes no value"] = "net no porta valor",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "no és un permís: usa net, run:<nom>, env:<NOM> o read:<camí>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read necessita un camí absolut, com read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run necessita un nom de programa, com run:docker",
  ["the build script {path} does not exist"] = "l'script de build {path} no existeix",
  ["the content of a file is a string"] = "el contingut d'un fitxer és un text",
  ["the module {name} is generated twice"] = "el mòdul {name} es genera dues vegades",
  ["the names luna and std are luna's"] = "els noms luna i std són de luna",
  ["the source of a module is a string"] = "el codi d'un mòdul és un text",
  ["{script} ended before it finished ({how})"] = "{script} ha acabat abans d'hora ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ necessita un script de build que generi fitxers (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "patrons de @build/ i de les fonts no es barregen en una crida",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "el mòdul {name} el genera build.lua i també és un fitxer font: {path}",
  ["an environment variable's name is a string"] = "el nom d'una variable d'entorn és un text",
  ["an input is the path of a file"] = "una entrada és el camí d'un fitxer",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} no està disponible a build.lua, que corre en un sandbox",
  ["use build.env(name)"] = "usa build.env(nom)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua no pot carregar bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "no es permet escriure {path}: build.lua només escriu a build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "deixa que build.lua descarregui (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programes permesos; sense valor: tots",
  ["variables build.lua may read; bare: any"] = "variables permeses; sense valor: totes",
  ["paths build.lua may read; bare: any"] = "camins permesos; sense valor: tots",
  ["give build.lua every permission"] = "dona a build.lua tots els permisos",
  ["never ask for a permission: refuse it"] = "no demana permisos: els rebutja",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} demana accés de {kind} a \"{target}\".",
  ["{script} requests {kind} access."] = "{script} demana accés de {kind}.",
  ["Requested by `{api}` at {where}."] = "Demanat per `{api}` a {where}.",
  ["Learn more at: luna --explain E1102"] = "Més informació: luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Executa de nou amb {flag} per evitar aquesta pregunta.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "Permetre? [y/n/A] (y = sí; n = no, denegar; A = permetre tots els permisos de {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Resposta no vàlida: escriu y, n o A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} necessita accés de {kind}{target} (E1102): passa {flag}, o afegeix \"{entry}\" a allow a [build] de Luna.toml",
  [" to {target}"] = " a {target}",
  ["archiving {what} failed (see the error above)"] = "ha fallat l'arxivament de {what} (vegeu l'error a dalt)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] =
  "build.cc necessita una taula, com { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc: std és un nom, com c11 o c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable necessita una taula, com { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "el nom de mòdul {name} s'usa dues vegades a build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "el mòdul natiu {name} de build.lua no es carrega aquí (E1108): els benchmarks i els doctests no el carreguen",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call}: objects és la llista que ha tornat build.cc o build.archive",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call}: el nom són lletres, dígits, _ . + i -",
  ["{call}: {field} is a list of strings"] = "{call}: {field} és una llista de textos",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch necessita una taula, com { url = \"https://…\", sha256 = \"<64 dígits hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch accepta una URL http, https o file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch: extract és true, o { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install pren un fitxer del projecte, o un que l'script ha fet o escrit a build.out: {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run executa luna, un programa de l'script, o un permès per run:<nom>",
  ["build.run takes its options as a table"] = "build.run pren les opcions com una taula",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run: cwd és un directori del projecte o de build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "instal·lat {files} a {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] = "el fitxer de {url} té el hash {got}, no {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] = "aquest projecte no té entrada Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "aquest projecte no té entrada Lua ([build] entry = false) ni build script",
  ["{program} is not on PATH"] = "{program} no és al PATH",
  ["@std.build exists only in build.lua"] = "@std.build només existeix a build.lua",
  ["The program runs with your rights, outside the sandbox."] = "El programa corre amb els teus drets, fora del sandbox.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call}: el flag {flag} no es permet (E1103): podria llegir o escriure un fitxer",
  ["{call}: a library is a name, as m or pthread (E1103)"] = "{call}: una biblioteca és un nom, com m o pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call}: un camí és una cadena sense cap byte NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call}: {path} és un enllaç, i build.lua no escriu a través d'enllaços (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call}: un mode és una cadena (E1103)",
  ["a name has no control characters"] =
  "un nom no té caràcters de control",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "no s'escriu la còpia de l'editor del que ha fet build.lua: {path} és un enllaç o no un directori",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install no escriu a través d'un enllaç: {path} ho és (o no és un directori)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "el binari no s'escriu a través d'un enllaç: {path} n'és un (o no és un directori)",
  ["the module name {name} clashes with {other} in build.lua"] = "el nom de mòdul {name} xoca amb {other} a build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call}: una font és un fitxer C o C++ (.c, .cc, .cpp, .cxx), mai assemblador ni una capçalera: {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call}: el codi de {path} té {directive}, que llegeix un fitxer o crea altres directives (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH és un nombre enter de segons entre 0 i {max}, no \"{value}\" (E1113)",
  ["a dependency name cannot be empty"] = "un nom de dependència no pot estar buit",
  ["a table needs exactly one of version and commit"] = "una taula necessita exactament una de version i commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit ha de tenir de 7 a 40 dígits hexadecimals",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "ha de ser una etiqueta de versió com v1.2.0 (o una taula amb commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: un nom git és <host>/<propietari>/<repositori>",
  ["{name}: leave out the .git suffix"] = "{name}: treu el sufix .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: la ruta ha de ser components de lletres, dígits, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: escriu el nom sense esquema (github.com/propietari/repo)",
  ["no version of {name} satisfies every requirement:"] = "cap versió de {name} compleix tots els requisits:",
  ["{from} wants {requirement}"] = "{from} demana {requirement}",
  ["none"] = "cap",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} no té versió per a {requirement} (hi ha: {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "els requisits de les dependències es canvien l'elecció els uns als altres",
  ["{package} gives the module {module}, a name of @std"] = "{package} dóna el mòdul {module}, un nom de @std",
  ["the module {module} is given by {first} and by {second}"] = "el mòdul {module} el donen {first} i {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] de Luna.toml no es pot editar: {why}",
  ["a git package needs a commit"] = "un paquet git necessita un commit",
  ["invalid name"] = "nom invàlid",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "està escrita en línia o amb claus amb punts; escriu una taula [dependencies]",
  ["line {n} has text after the value"] = "la línia {n} té text després del valor",
  ["line {n} is not a key and a value"] = "la línia {n} no és una clau i un valor",
  ["line {n}: a value on one line was expected"] = "línia {n}: s'esperava un valor en una línia",
  ["modules must be an array of strings"] = "modules ha de ser un array de cadenes",
  ["package must be an array of tables"] = "package ha de ser un array de taules",
  ["requires must be an array of strings"] = "requires ha de ser un array de cadenes",
  ["the package appears twice"] = "el paquet apareix dues vegades",
  ["the table appears twice"] = "la taula apareix dues vegades",
  ["tree must be h1: and a base64 sha256"] = "tree ha de ser h1: i un sha256 en base64",
  ["version must be a string"] = "version ha de ser una cadena",
  ["version {version} is not one luna knows (it knows {known})"] = "luna no coneix la versió {version} (coneix {known})",
  ["{file}: {problem}"] = "{file}: {problem}",
  ["{text}: expected <name> <requirement>"] = "{text}: s'esperava <nom> <requisit>",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "l'arbre a la memòria cau {dir} té hash {actual}, no {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] = "{path}: un nom amb salt de línia no pot ser en un arbre",
  ["{tree} is not in the cache"] = "{tree} no és a la memòria cau",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} s'ha de baixar i --offline (o LUNA_OFFLINE=1) prohibeix la xarxa",
  ["{url}: HTTP {status}"] = "{url}: HTTP {status}",
  ["{url}: only https is allowed"] = "{url}: només es permet https",
  ["{url}: the archive cannot be extracted: {error}"] = "{url}: no es pot extreure l'arxiu: {error}",
  ["{url}: too many redirects"] = "{url}: massa redireccions",
  ["{url}: {error}"] = "{url}: {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "cap commit {prefix}: amb un hash curt només es troben els commits als quals apunta una etiqueta o branca; usa els 40 dígits",
  ["the commit {prefix} is ambiguous"] = "el commit {prefix} és ambigu",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} no és un amfitrió del qual luna pugui baixar arxius (GitHub, GitLab, Forgejo i Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} no anuncia HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} no té el commit {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) no és a la memòria cau i --offline (o LUNA_OFFLINE=1) prohibeix la xarxa",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version}: els fitxers que serveix l'amfitrió tenen hash {actual} i Luna.lock fixa {expected}",
  ["{name}: no such repository ({url})"] = "{name}: sense repositori ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url}: no és un repositori git (la resposta no és el protocol HTTP intel·ligent de git)",
  ["a git repository at a commit"] = "un repositori git en un commit",
  ["never use the network (an error for what must be fetched)"] = "no usa la xarxa (error si cal baixar alguna cosa)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "cap Luna.toml aquí ni a sobre: executa `luna add` dins d'un projecte (luna init en crea un)",
  ["note:"] = "nota:",
  ["nothing to change"] = "res a canviar",
  ["the latest tag of a git repository"] = "l'última etiqueta d'un repositori git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} no té etiquetes semver: fixat a la branca per defecte en {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} ja és una dependència (luna add {name}@latest l'actualitza)",
  ["{name} is named twice"] = "{name} es repeteix",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name}: l'arbre dona altres mòduls que Luna.lock ({actual} en lloc de {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ necessita una versió, un commit o latest",
  ["{package} already gives the module {module}"] = "{package} ja dona el mòdul {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} no és ni una etiqueta de versió ni un commit",
  ["not empty or 0: no network, only the cache"] = "no buit ni 0: sense xarxa, només la caché",
  ["Luna.lock is not in luna's form"] = "Luna.lock no té la forma de luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "a Luna.lock li falta una dependència de Luna.toml: executa luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Ajusta Luna.toml i Luna.lock al codi",
  ["add, remove and check what the code needs"] = "afegeix, treu i revisa el que el codi necessita",
  ["and {n} more"] = "i {n} més",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "no canvia res: llista el que canviaria i surt amb 1 si alguna cosa canviaria",
  ["for CI: change nothing, fail if anything would change"] = "per a CI: no canvia res, falla si alguna cosa canviaria",
  ["luna tidy would change {n} thing(s)"] = "luna tidy canviaria {n} cosa/es",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "cap Luna.toml aquí ni a sobre: executa `luna tidy` dins d'un projecte (luna init en crea un)",
  ["nothing requires it"] = "res no el requereix",
  ["required at {place}"] = "requerit a {place}",
  ["the module {module} is required but no dependency gives it"] =
  "el mòdul {module} es requereix però cap dependència el dona",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] =
  "{api} necessita accés {kind}{target} (E1102): passa {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "el mirall de les dependències no s'escriu a través d'un enllaç: {path} ho és (o no és un directori)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "un altre luna (procés {pid}) està canviant les dependències d'aquest projecte; he esperat {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml no és TOML vàlid",
  ["the result would not be valid TOML ({why})"] = "el resultat no seria TOML vàlid ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "el resultat no diria el que es volia (un [dependencies] dins d'una cadena multilínia?)",
  ["must not contain control characters, quotes or backslashes"] =
  "no pot tenir caràcters de control, cometes ni barres invertides",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name}: la versió, el commit o el requisit té un caràcter que no es pot escriure a Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "les dependències necessiten més de {max} paquets: luna deixa de resoldre-les",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dependències semblen sense ús i no se'n treu cap: el codi requereix mòduls amb un nom que luna no pot llegir:",
  ["kept: {names}"] = "resten: {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "el build.lua de {package} genera el mòdul {module}, {why}",
  ["the project's build.lua"] = "el build.lua del projecte",
  ["a name that {who} has"] = "un nom que {who} té",
  ["a name of @std, luna or Lua"] = "un nom de @std, luna o Lua",
  ["which is not under a name the package owns ({names})"] = "que no és sota un nom del paquet ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS: {entry} no és host=<base http local>",
  ["{first} and {second} both generate the file {path}"] = "{first} i {second} generen el mateix fitxer {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] =
  "no es pot avalar el mirall de les dependències: {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "la memòria cau és privada del seu usuari: {path} és un enllaç, és d'una altra persona o qualsevol hi pot escriure; corregeix-ne el propietari i el mode, o posa LUNA_CACHE_DIR en un directori teu",
  ["commit must be 40 hexadecimal digits"] = "commit ha de ser de 40 dígits hex",
  ["line {n}: {name} is written twice"] = "línia {n}: {name} duplicat",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "les dependències: <host>/<ruta>, amb @versió, @commit o @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} no és <host>/<ruta>, el nom d'un repositori git",
  ["a git repository, in the 1.x series"] = "un repositori git, de la sèrie 1.x",
  ["name its source: luna add <host>/<path>"] = "indica'n la font: luna add <host>/<ruta>",
  ["Add dependencies: git repositories"] = "Afegeix dependències: repositoris git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Inicia el REPL: Lua que escrius, amb els resultats",
  ["interrupted"] =
  "interromput",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "historial no escrit: les entrades d'aquesta sessió es perden ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help per a ajuda",
  ["search"] =
  "cerca",
  ["no match"] =
  "cap",
  ["{usage} needs an argument"] =
  "{usage} necessita un argument",
  ["{name} is not loaded"] =
  "{name} no està carregat",
  ["no module is loaded from the project"] =
  "cap mòdul del projecte està carregat",
  ["reloaded: {names}"] =
  "recarregat: {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "els mòduls natius de build.lua no es poden requerir al REPL ({names}): luna no carrega objectes compartits",
  ["no welcome and no goodbye"] =
  "sense benvinguda ni comiat",
  ["(error without a message)"] =
  "(error sense missatge)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "atura una entrada després d'aquests segons (per defecte: sense límit)",
  ["July 20, 1969 A.D."] =
  "20 jul. 1969 d. C.",
  ["Here Men from the Planet Earth"] =
  "Aquí homes del planeta Terra",
  ["First set Foot upon the Moon"] =
  "van pisar la Lluna primers",
  ["We came in Peace for all Mankind"] =
  "Vam venir en pau per a tota la humanitat",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help per a l'ajuda · Ctrl-D per sortir",
  ["{years} years ago today"] =
  "fa {years} anys, avui",
  ["Mission complete. Safe travels, astronaut."] =
  "Missió complerta. Bon viatge, astronauta.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, hem tingut un problema. Bon viatge, astronauta.",
  ["Keys"] =
  "Tecles",
  ["move along the line"] =
  "mou per la línia",
  ["move by word"] =
  "per paraula",
  ["cut a word, to the start, to the end"] =
  "talla paraula, a l'inici, al final",
  ["paste what was cut"] =
  "enganxa el tallat",
  ["add a line"] =
  "línia nova",
  ["complete"] =
  "completa",
  ["history that starts with what is typed"] =
  "historial que comença pel que s'ha escrit",
  ["search the history"] =
  "cerca a l'historial",
  ["clear the screen"] =
  "neteja la pantalla",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "esborra l'entrada, atura el que corre, o surt en una línia buida",
  ["quit on an empty line"] =
  "surt amb la línia buida",
  ["Commands"] =
  "Comandes",
  ["this help"] =
  "l'ajuda",
  ["the documentation of a name"] =
  "la documentació d'un nom",
  ["run a file in the session"] =
  "executa un fitxer a la sessió",
  ["forget a module, or every project module"] =
  "oblida un mòdul, o tots els del projecte",
  ["a new session"] =
  "una sessió nova",
  ["quit"] =
  "surt",
  ["a host serves this project already"] =
  "un host ja serveix aquest projecte",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Afegeix biblioteques del costat de luna al projecte del pont (luna add)",
  ["added [bridge] to {path}"] =
  "[bridge] afegit a {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compila un binari de luna només amb el que usa el pont",
  ["built {path} ({count} @std modules)"] =
  "compilat {path} ({count} mòduls @std)",
  ["kept {path} as is"] =
  "{path} intacte",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "no hi ha Luna.toml aquí ni a dalt: executa primer `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "recarrega els mòduls del costat de luna quan canvien i registra cada crida",
  ["run in the background (the log is in the host's directory)"] =
  "s'executa en segon pla (el registre és al directori del host)",
  ["Run luna beside an engine that embeds Lua"] =
  "Executa luna al costat d'un motor que incrusta Lua",
  ["Run the host for the project in the current directory"] =
  "Executa el host del projecte del directori actual",
  ["the build for {target} failed"] =
  "build per a {target} fallida",
  ["the dependencies, as luna add takes them"] =
  "les dependències, com les pren luna add",
  ["the engine's project (default: the current directory)"] =
  "el projecte del motor (per defecte: el directori actual)",
  ["the host did not start: {message} (its log: {log})"] =
  "el host no ha arrencat: {message} (el seu registre: {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "l'SDK, [bridge] i bridge/ a game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "el destí, repetible (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Escriu l'SDK al projecte d'un motor",
  ["wrote {path}"] =
  "escrit {path}",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (per defecte), grouped, dot, json, svg o treemap (el que aporta cada mòdul)",
  ["for svg: down (default), right or radial"] = "per a svg: down (per defecte), right o radial",
  ["for svg: box (default) or dot"] = "per a svg: box (per defecte) o dot",
  ["write there (default: standard output)"] = "escriu allà (per defecte: la sortida estàndard)",
  ["expand @std: its modules, internal parts and native cores"] =
  "expandeix @std: els seus mòduls, parts internes i nuclis natius",
  ["the packages of Luna.lock, not the modules"] = "els paquets de Luna.lock, no els mòduls",
  ["what each module adds to a binary, and what removing it saves"] =
  "el que cada mòdul afegeix a un binari, i el que estalvia treure'l",
  ["for --sizes: os/arch (default: the host)"] = "per a --sizes: os/arch (per defecte: l'amfitrió)",
  ["for --sizes: what to optimize for (default: speed)"] = "per a --sizes: què optimitzar (per defecte: speed)",
  ["only what a module depends on and what uses it"] = "només d'allò que depèn un mòdul i el que l'usa",
  ["cut the tree at N levels"] = "talla l'arbre a N nivells",
  ["the project's modules as a tree"] = "els mòduls del projecte com a arbre",
  ["a picture of the modules"] = "una imatge dels mòduls",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "El graf surt dels require literals que luna build troba al bytecode; no s'executa res.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} no és al graf d'aquest programa (les parts de @std es veuen amb --std)",
  ["--layout and --style are for --format svg"] = "--layout i --style són per a --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps mostra els paquets: sense fitxer, --sizes, --focus, --std ni --depth",
  ["--deps is shown as tree, dot or json"] = "--deps es mostra com a tree, dot o json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} escriu una imatge: useu -o <fitxer> o redirigiu la sortida",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps necessita un projecte: no hi ha Luna.toml aquí ni a sobre",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "ni fitxer d'entrada ni Luna.toml aquí o a sobre: passeu un fitxer (luna graph app.lua) o creeu un projecte (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "aquest projecte no té entrada Lua ([build] entry = false): passeu un fitxer (luna graph src/app.lua)",
  ["no dependencies"] = "sense dependències",
  ["modules"] = "mòduls",
  ["cycles"] = "cicles",
  ["runtime (the Lua VM): {size}"] = "runtime (la VM de Lua): {size}",
  ["modules: {size}"] = "mòduls: {size}",
  ["depends on"] = "depèn de",
  ["nothing"] = "res",
  ["project"] = "projecte",
  ["packages"] = "paquets",
  ["what each module adds to a binary"] = "el que cada mòdul afegeix a un binari",
  ["line {n}"] = "línia {n}",
  ["As a tree"] = "Com a arbre",
  ["write failed: {error}"] = "no s'ha escrit: {error}",
  ["own size"] = "mida",
  ["if removed"] = "en treure'l",
  ["The module graph"] = "Graf de mòduls",
  ["non-literal requires"] = "require no literals",
  ["what each module, @std's too, adds to a binary"] = "el que cada mòdul, també @std, afegeix al binari",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Mostra com encaixen els mòduls: arbre, imatge, DOT o JSON",
  ["used by"] = "usat per",
  ["built {name} in {seconds} s"] = "fet {name} en {seconds} s",
  ["built {made}"] = "fet {made}",
  ["in {into}"] = "a {into}",
  ["{n} target"] = { one = "{n} destí", other = "{n} destins" },
  ["{n} object"] = { one = "{n} objecte", other = "{n} objectes" },
  ["build.summary takes a table with at least made = \"…\""] = "build.summary rep una taula amb almenys made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary: message anomena {name}, que no és un camp",
  ["resolve"] = "resol",
  ["compile"] = "compila",
  ["link"] = "enllaç",
  ["compile runtime"] = "compila runtime",
  ["compile {module} ◆"] = "compila {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary: {field} no pot estar buit",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary: {field} ha de ser un nombre enter (0 o més)",
  ["build.summary: {field} must be text"] = "build.summary: {field} ha de ser text",
  ["build.summary: {field} is not a field"] = "build.summary: {field} no és un camp",
  ["build.summary is called once"] = "build.summary: una sola crida",
  ["generated"] = "generat",
  ["not fetched"] = "no baixat",
  ["some dependencies are not fetched: luna tidy fetches them"] =
  "hi ha dependències sense baixar: luna tidy les baixa",
  ["not in Luna.lock"] = "no és a Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} és un mòdul del programa: -o sobreescriuria el teu codi",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t i -O són per a --sizes (i --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml té [dependencies] però no hi ha Luna.lock: executa luna tidy per resoldre-les i fixar-les",
  ["a module name may only hold letters, digits, _, . and -"] = "un nom de mòdul només admet lletres, dígits, _, . i -",
}
