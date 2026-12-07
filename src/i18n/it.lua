-- luna in Italian: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- legge un programma dallo standard input, ed è un terminale: passagli un programma con una pipe, o usa luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e richiede il codice da eseguire: luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "esegue codice Lua dalla riga di comando (`luna -` lo legge da stdin): luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (forse {name}?)",
  ["(an empty git repository)"] = "(un repository git vuoto)",
  [", {n} skipped"] = ", {n} saltati",
  [", {n} todo"] = ", {n} da f.",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check e --fix richiedono un progetto (un Luna.toml qui o sopra)",
  ["--clear needs --watch"] = "--clear richiede --watch",
  ["--watch cannot watch standard input"] = "--watch non segue lo standard input",
  ["--port needs --serve"] = "--port richiede --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o vuole un solo target ({n} dati): con più target, ogni binario è <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 file alla volta, 10 s ciascuno",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Un runtime Lua 5.1 e la sua toolchain in un solo binario statico.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Un nome è del progetto, poi di @std; serve un progetto. File e @std funzionano ovunque. Vedi internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Chiedine uno: `luna doc <nome>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Chiedine uno: `luna doc @std.fs.read`. Tutta la documentazione di luna, come sito: `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilatore C (driver Clang completo)",
  ["C++ compiler"] = "Compilatore C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Controlla il codice Lua: bug e stile (come Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compila un programma Lua, o il progetto, in eseguibili statici",
  ["Contents"] = "Indice",
  ["Contents of this page"] = "In questa pagina",
  ["Copy and transform object files"] = "Copia e trasforma file oggetto",
  ["Create a project (Luna.toml, src/, tests/)"] = "Crea un progetto (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Crea e modifica librerie statiche",
  ["Deprecated"] = "Deprecato",
  ["Description"] = "Descrizione",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "I diagnostici sono quelli di luna lint (codici, livelli, [lint] di Luna.toml) e la formattazione quella di luna fmt. Vedi docs/start/editors.md per ogni editor.",
  ["Display the structure of an ELF file"] = "Mostra la struttura di un file ELF",
  ["Make Windows import libraries"] = "Crea librerie di importazione",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documenta il progetto dal suo Lua annotato (o mostra un nome)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Strumenti integrati (stessi argomenti dei loro omologhi LLVM/binutils)",
  ["Errors"] = "Errori",
  ["Every documented name"] = "Nomi documentati",
  ["Existing files are never overwritten."] = "I file esistenti non vengono mai sovrascritti.",
  ["Extends {types}"] = "Estende {types}",
  ["Fields"] = "Campi",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] =
  "Formatta il codice Lua nello stile di luna ([fmt] di Luna.toml)",
  ["Found in the code"] = "Nel codice",
  ["Functions"] = "Funzioni",
  ["Generate the index of a static library"] = "Genera l'indice di una libreria statica",
  ["Guides"] = "Guide",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "In una directory cerca test_*.lua e *_test.lua, ricorsivamente e senza entrare nelle directory nascoste; un file dato esplicitamente viene eseguito anche se non corrisponde. Ogni file gira nel suo processo, come con `luna run`.",
  ["Index"] = "Indice",
  ["Language"] = "Lingua",
  ["List the symbols of an object file"] = "Elenca i simboli di un file oggetto",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS non ha finito in {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS è fallito (codice {code}): {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS non è installato in {path} (compila luna con xmake)",
  ["LuaLS's report cannot be read: {message}"] = "report di LuaLS illeggibile: {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, un file per modulo, in [doc] output",
  ["Mentioned in:"] = "Citato in:",
  ["Menu"] = "Menu",
  ["Metamethods"] = "Metametodi",
  ["Methods"] = "Metodi",
  ["Modules"] = "Moduli",
  ["Nothing matches the search."] = "Nulla corrisponde alla ricerca.",
  ["Nothing to document here yet."] = "Ancora niente da documentare qui.",
  ["Operators"] = "Operatori",
  ["Other"] = "Altro",
  ["Parameter"] = "Parametro",
  ["Parameters"] = "Parametri",
  ["Programs"] = "Programmi",
  ["Re-exports"] = "Riesportati",
  ["Remove symbols and debug information"] = "Rimuove simboli e informazioni di debug",
  ["Returns"] = "Ritorna",
  ["Returns nil, a message and a code."] = "Restituisce nil, un messaggio e un codice.",
  ["Returns nil, a message and a code: {codes}."] = "Restituisce nil, un messaggio e un codice: {codes}.",
  ["Run a Lua script, or the project's entry"] = "Esegue uno script Lua, o l'ingresso del progetto",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Esegue i task del progetto ([tasks] di Luna.toml)",
  ["Run the tests (@std.test)"] = "Esegue i test (@std.test)",
  ["Search"] = "Cerca",
  ["Search names, text or signatures (string -> integer)"] = "Cerca nomi, testo o firme (string -> integer)",
  ["Search the documentation"] = "Cerca nella documentazione",
  ["See also: {names}"] = "Vedi anche: {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Servire gli editor: LuaLS con i lint e lo stile di luna",
  ["Show the version (also -V, --version)"] = "Mostra la versione (anche -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "mostra tutti i campi della build: commit, Lua, LLVM, target",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Zittisci un punto con un commento: ---@diagnostic disable-next-line: <name>. I livelli del progetto in [lint.levels] di Luna.toml.",
  ["Site"] = "Sito",
  ["Skip to the content"] = "Vai al contenuto",
  ["Switch to the dark theme"] = "Passa al tema scuro",
  ["Switch to the light theme"] = "Passa al tema chiaro",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "Gli strumenti integrati rispondono anche al proprio nome: con un link `cc -> luna`, `cc hello.c` equivale a `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "La ricerca richiede JavaScript; l'indice elenca tutti i nomi.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "Lo stile è quello di luna (2 spazi, 120 colonne, virgolette doppie) con [fmt] di Luna.toml sopra: ogni opzione del formattatore, per nome. Vedi internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Questa pagina non è ancora tradotta.",
  ["Type"] = "Tipo",
  ["Types"] = "Tipi",
  ["Values"] = "Valori",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Senza file di ingresso, compila il progetto (il Luna.toml più vicino salendo): ingresso, directory di uscita, ottimizzazione e target vengono dalla sezione [build], e le opzioni li sostituiscono.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}): `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` è nei Topics di {module}, che non ha questo elemento",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` è privato: la documentazione di un elemento pubblico lo collega, e non ha pagina",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` non nomina nulla di noto alla documentazione del progetto o di @std",
  ["a file, in the terminal (in a project or not)"] = "un file, nel terminale (in un progetto o no)",
  ["a message has a bad Content-Length: {value}"] = "messaggio con Content-Length errato: {value}",
  ["a message has no Content-Length header"] = "un messaggio senza intestazione Content-Length",
  ["a message's header is too long"] = "intestazione di messaggio troppo lunga",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "un nome (greet.hello, User:greeting, @std.fs.read), @std (i suoi moduli) o file Lua",
  ["a name of @std"] = "un nome di @std",
  ["a project in ./hello"] = "un progetto in ./hello",
  ["a script and its arguments"] = "uno script e i suoi argomenti",
  ["a small binary of app.lua"] = "un binario piccolo di app.lua",
  ["a task, after its depends"] = "un task, dopo i suoi depends",
  ["a task, with arguments for it"] = "un task, con argomenti per esso",
  ["alias"] = "alias",
  ["allow (silence) a lint, a code or a group"] = "consente (zittisce) un lint, codice o gruppo",
  ["also what is private (_name, ---@private, ---@package)"] =
  "anche ciò che è privato (_nome, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] = "applica le correzioni sicure, poi segnala il resto",
  ["arguments after -- need exactly one task name"] = "gli argomenti dopo -- richiedono un solo nome di task",
  ["cannot read {path}"] = "illeggibile: {path}",
  ["class"] = "classe",
  ["code {code}"] = "codice {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "colori pure senza terminale (0-3: nessuno, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] =
  "compilazione di {what} fallita: {file} (vedi l'errore sopra)",
  ["copy as Markdown"] = "copia come Markdown",
  ["copy the link"] = "copia il link",
  ["created project {name} in the current directory"] = "progetto {name} creato nella directory corrente",
  ["created project {name} in {path}"] = "progetto {name} creato in {path}",
  ["dependency cycle: {path}"] = "ciclo di dipendenze: {path}",
  ["do not ask the linter about the failures"] = "non chiedere al linter dei fallimenti",
  ["do not create a git repository"] = "non creare un repository git",
  ["do not lint the program before compiling it"] = "niente lint prima di compilare",
  ["docs from {type}"] = "docs da {type}",
  ["documented"] = "documentato",
  ["does not exist: {path}"] = "non esiste: {path}",
  ["embedded: {files}, {size}"] = "incorporati: {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "uscito con codice {code}",
  ["exited with {how}"] = "uscito con {how}",
  ["exited without reporting ({how})"] = "uscito senza report ({how})",
  ["expected an error ({text}), but there was none"] = "atteso un errore ({text}), nessuno",
  ["expected an error with {text}, got {got}"] = "atteso un errore con {text}, arrivato {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] = "spiega un codice di errore, avviso o lint (E0101, L2050)",
  ["failures:"] = "fallimenti:",
  ["field"] = "campo",
  ["files and directories (default: the project)"] = "file e directory (default: il progetto)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "file e directory (default: il progetto); - formatta stdin su stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] = "file in parallelo (default: jobs di [test], o i core)",
  ["fix what can be fixed safely"] = "corregge ciò che è sicuro",
  ["for CI: exit 1 when a file is not formatted"] = "per la CI: esce con 1 se un file non è formattato",
  ["found by the linter: {code} {name}: {message}"] = "trovato dal linter: {code} {name}: {message}",
  ["from {type}"] = "da {type}",
  ["function"] = "funzione",
  ["guide"] = "guida",
  ["has nothing to run: set script, luna or depends"] = "non esegue nulla: imposta script, luna o depends",
  ["how much of the public API has docs and examples, per module"] =
  "quanto dell'API pubblica ha documentazione ed esempi, per modulo",
  ["invalid define '{define}'"] = "define non valido '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nome di pacchetto non valido {name}: deve seguire [a-z][a-z0-9_-]* (al massimo 64 caratteri)",
  ["invalid pattern {pattern}"] = "pattern non valido {pattern}",
  ["invalid target: {target}"] = "target non valido: {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "il suo formato di bytecode Lua ({bits} bit, {endian}-endian) differisce dall'host; target non ancora supportato",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "continuare: dopo la prima volta, riesegue i file di test che caricano un file cambiato (e i nuovi)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "uccide un file dopo questi secondi, 0 = mai (default: timeout di [test], o 60)",
  ["killed by signal {signal}"] = "ucciso dal segnale {signal}",
  ["link failed (see the error above)"] = "link fallito (vedi l'errore sopra)",
  ["linking {what} failed (see the error above)"] = "link di {what} fallito (vedi l'errore sopra)",
  ["list every lint: code, name, group, default level"] = "elenca ogni lint: codice, nome, gruppo, livello",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std risponde nel terminale e non scrive alcun sito; per la documentazione di luna come sito, usa luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc richiede un progetto qui (un Luna.toml qui o sopra); file e @std funzionano ovunque",
  ["luna doc serves localhost only"] = "luna doc serve solo localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc accetta file Lua, o un nome; non entrambi, né più nomi",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc: sito servito su http://localhost:{port}/ (Ctrl-C lo ferma)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc: {count} annotazione/i scritta/e in {files} file; ne restano {left} (nessun tipo che LuaLS deduca)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc: {count} valore/i di esempio riscritti",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc: {count} file in {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc: {count} pagina/e in {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt cambierebbe questo file da questa riga",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt: {changed} di {total} file formattati",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt: {changed} di {total} file cambierebbero",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint: {count} correzione/i in {files} file",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint: {errors} errore/i, {warnings} avviso/i in {files} file",
  ["luna lsp: LuaLS stopped; restart the language server"] = "luna lsp: LuaLS si è fermato; riavvia il language server",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp: Luna.toml: {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "la documentazione di luna non è installata in {dir}; esegui xmake per costruirla",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "lingua di luna: en, es, pt, fr, it, ro, ca (default: LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna: applica il fix di {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna: il tour della documentazione di luna è su http://localhost:{port}/ (Ctrl-C lo ferma)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "rende errore un lint, codice o gruppo (-D warnings: ogni avviso)",
  ["md (one file per module and type) or json (the model)"] = "md (un file per modulo e tipo) o json (il modello)",
  ["method"] = "metodo",
  ["module"] = "modulo",
  ["module not found: {name}"] = "modulo non trovato: {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "deve essere MAJOR.MINOR.PATCH (es. 0.1.0)",
  ["must be a colour as #rrggbb"] = "deve essere un colore #rrggbb",
  ["must be a non-empty array of strings"] = "deve essere un array di stringhe non vuoto",
  ["must be a relative path inside the project, without . or .. components"] =
  "deve essere un percorso relativo nel progetto, senza componenti . o ..",
  ["must be a string"] = "deve essere un testo",
  ["must be a table"] = "dev'essere tabella",
  ["must be a table of strings"] = "deve essere tabella di stringhe",
  ["must be a whole number of seconds, 0 or more"] = "deve essere un numero intero di secondi, 0 o più",
  ["must be a whole number, 0 or more"] = "deve essere un numero intero, 0 o più",
  ["must be an array of strings"] = "deve essere un array di testi",
  ["must be luna or system"] = "deve essere luna o system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "deve essere en, es, pt, fr, it, ro o ca",
  ["must be speed, size or debug"] = "deve essere speed, size o debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] =
  "deve seguire [a-z0-9][a-z0-9_:-]* (al massimo 64 caratteri)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "deve seguire [a-z][a-z0-9_-]* (massimo 64 caratteri)",
  ["native module not installed: @std.{name} (missing {path})"] =
  "modulo nativo non installato: @std.{name} (manca {path})",
  ["next steps:"] = "e poi:",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "nessun Luna.toml qui né sopra: senza percorsi, luna fmt lavora su un progetto\nindica cosa formattare (luna fmt src/ file.lua) o usa - per stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "nessun Luna.toml qui né sopra: senza percorsi, luna lint lavora su un progetto\nindica cosa controllare (luna lint src/ file.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "nessun Luna.toml qui o sopra: esegui `luna task` in un progetto (luna init ne crea uno)",
  ["no benchmarks found"] = "nessun benchmark trovato",
  ["no build report"] = "niente report",
  ["no free port from {port} to the 20 ports after it"] = "nessuna porta libera da {port} alle 20 successive",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "nessun file di ingresso né Luna.toml qui o sopra: passa un file (luna build app.lua) o crea un progetto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "nessuno script né Luna.toml qui o sopra: passa un file (luna run --watch app.lua) o crea un progetto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "nessuno script né Luna.toml qui o sopra: passa un file (luna run app.lua) o crea un progetto (luna init)",
  ["no such directory: {path}"] = "directory inesistente: {path}",
  ["no such lint or group: {name}{hint}"] = "lint o gruppo inesistente: {name}{hint}",
  ["no such source: {path}"] = "sorgente assente: {path}",
  ["no task named {name}"] = "nessun task {name}",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "nessun task: aggiungi una tabella [tasks.<nome>] a Luna.toml",
  ["no tests found"] = "nessun test",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require non statico: il modulo va incluso con un require letterale o fallirà a runtime",
  ["not empty: no colors (no-color.org)"] = "non vuota: niente colori (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "niente è documentato come {name}{hint}",
  ["nothing to run"] = "niente da eseguire",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] =
  "nessun posto per la cache: imposta LUNA_CACHE_DIR (o HOME)",
  ["one function, in the terminal"] = "una funzione, nel terminale",
  ["only musl is supported on linux"] = "su linux è supportato solo musl",
  ["only gnu (mingw-w64) is supported on windows"] = "su windows è supportato solo gnu (mingw-w64)",
  ["@std.{module} cannot be used on {system} yet: {reason}"] =
  "@std.{module} non si può ancora usare su {system}: {reason}",
  ["only some tests"] = "solo alcuni test",
  ["operating system not supported yet"] = "sistema operativo non ancora supportato",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), architettura o triple; ripetibile; default: l'host",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binario di uscita (default: dist/<name> in un progetto, altrimenti l'ingresso senza .lua nella directory corrente); un solo target",
  ["package name (default: the directory's name)"] = "nome del pacchetto (default: quello della directory)",
  ["path leaves the module: {path}"] = "il percorso esce dal modulo: {path}",
  ["pattern {pattern} matches {n} files"] = "il pattern {pattern} trova {n} file",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (default), short (una riga) o json (un oggetto)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "stampa una guida per agenti IA: come usare luna e leggere la doc",
  ["print the tasks in the order they would run, and run none"] =
  "mostra i task nell'ordine di esecuzione, senza eseguirne",
  ["printed {got}, expected {expected}"] = "ha stampato {got}, atteso {expected}",
  ["private"] = "privato",
  ["program"] = "programma",
  ["required table"] = "tabella richiesta",
  ["restart it when a file it loaded (or Luna.toml) changes"] = "lo riavvia quando cambia un file caricato (o Luna.toml)",
  ["restarting: {what}"] = "riavvio: {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "non riscrive nulla: elenca cosa cambierebbe, esce con 1 se serve",
  ["rewrite the snapshots (test.snapshot) that differ"] = "riscrive gli snapshot (test.snapshot) diversi",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "solo i test il cui nome completo (\"gruppo > test\") segue il pattern Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "esegue i benchmark (*_bench.lua, bench_*.lua; @std.bench) invece dei test, un file alla volta",
  ["run the examples and write the values the code gives after their -->"] =
  "esegue gli esempi e scrive dopo il loro --> i valori che dà il codice",
  ["run the examples of the docs (doctests); write nothing"] =
  "esegue gli esempi della documentazione (doctest); non scrive nulla",
  ["run the examples of the docs, as luna test does"] = "esegue gli esempi della documentazione, come luna test",
  ["runtime sources missing in {path}"] = "sorgenti del runtime assenti in {path}",
  ["script and luna cannot both be set"] = "script e luna non possono coesistere",
  ["searched in:"] = "cercato in:",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "serve la documentazione di luna su localhost: le sue guide e il riferimento di @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "serve il sito su localhost, ricostruito e ricaricato a ogni modifica",
  ["show each step and each compiler command"] = "mostra passi e comandi del compilatore",
  ["signal {signal}"] = "segnale {signal}",
  ["since {version}"] = "da {version}",
  ["source"] = "sorgente",
  ["src/, every warning an error (for CI)"] = "src/, ogni avviso un errore (per la CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "avviato dall'editor, che gli parla via stdin e stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "parlare via stdin e stdout (predefinito; gli editor lo aggiungono)",
  ["target not installed: {triple} (missing {path})"] = "target non installato: {triple} (manca {path})",
  ["task {name} failed: {how}"] = "task {name} fallito: {how}",
  ["task {name}: the script {path} does not exist"] = "task {name}: lo script {path} non esiste",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "file e directory di test (default: paths di [test], o .)",
  ["the background's color, when the terminal does not tell it"] = "il colore dello sfondo, se il terminale non lo dice",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "la base della cache senza LUNA_CACHE_DIR (default: ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "il nome della directory {name} non è un nome di pacchetto valido ([a-z][a-z0-9_-]*, massimo 64 caratteri): usa --name <name>",
  ["the document changed while it was formatted"] = "il documento è cambiato durante la formattazione",
  ["the example should have raised an error, and it did not"] = "l'esempio doveva sollevare un errore e non l'ha fatto",
  ["the file is read-only"] = "il file è di sola lettura",
  ["the files have no directory in common besides /"] = "i file non hanno in comune altra directory che /",
  ["the modules of @std, in the terminal"] = "i moduli di @std, nel terminale",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "l'uscita sovrascriverebbe l'ingresso ({path}); scegline un'altra con -o",
  ["the program's entry (default: the project's)"] = "l'ingresso del programma (default: quello del progetto)",
  ["the project's entry, restarted on changes"] = "l'ingresso del progetto, riavviato ai cambi",
  ["a program on standard input, as luna -"] = "un programma sullo standard input, come luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "il sito del progetto, in [doc] output (dist/doc)",
  ["the project, for two targets"] = "il progetto, per due target",
  ["the runtime"] = "il runtime",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "lo script, o - per un programma sullo standard input (default: l'ingresso del progetto)",
  ["the script's arguments (in `arg` and `...`)"] = "gli argomenti dello script (in `arg` e `...`)",
  ["the share of documented items, per module"] = "la quota di elementi documentati, per modulo",
  ["the site has no page at {path}"] = "il sito non ha pagine in {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "la lingua del sistema, salvo se ci sono LC_ALL o LC_MESSAGES",
  ["the tasks to run (default: list them)"] = "i task da eseguire (default: elencarli)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "il tipo di terminale: *-256color dà 256 colori, dumb nessuno",
  ["the value is {got}, and the example expects {expected}"] = "il valore è {got} e l'esempio si aspetta {expected}",
  ["the whole project"] = "tutto il progetto",
  ["the width of the help when it is not a terminal"] = "la larghezza dell'aiuto fuori da un terminale",
  ["these files already exist, nothing was written:"] = "questi file esistono già, non è stato scritto nulla:",
  ["timed out after {seconds} s"] = "tempo scaduto dopo {seconds} s",
  ["total"] = "totale",
  ["truecolor or 24bit: 16 million colors"] = "truecolor o 24bit: 16 milioni di colori",
  ["unknown @std module: {name}"] = "modulo @std sconosciuto: {name}",
  ["unknown architecture: {name}"] = "architettura sconosciuta: {name}",
  ["unknown code {code}{hint}"] = "codice ignoto {code}{hint}",
  ["unknown directive '{name}'"] = "direttiva sconosciuta '{name}'",
  ["unknown flag {flag}"] = "opzione ignota {flag}",
  ["unknown key"] = "chiave ignota",
  ["unknown operating system: {name}"] = "sistema operativo sconosciuto: {name}",
  ["unknown table"] = "tabella ignota",
  ["unsupported character in the path"] = "carattere non supportato nel percorso",
  ["value"] = "valore",
  ["warn for a lint, a code or a group"] = "avvisa per un lint, un codice o un gruppo",
  ["watching {n} file"] = { one = "osservo {n} file", other = "osservo {n} file" },
  ["what to optimize for (default: speed)"] = "cosa ottimizzare (default: speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "se il programma fallisce, non chiedere al linter dell'errore",
  ["where (default: the current directory; created if missing)"] =
  "dove (default: la directory corrente; creata se manca)",
  ["where --format writes (a directory; - is stdout)"] = "dove scrive --format (una directory; - è stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] =
  "dove luna build tiene il runtime compilato e gli oggetti @std",
  ["where the compiled runtime and @std objects are kept"] = "dove stanno il runtime compilato e gli oggetti @std",
  ["with --serve, the first port tried (default 4242)"] = "con --serve, la prima porta provata (predefinita 4242)",
  ["with --watch, clear the screen before each run"] = "con --watch, pulisce lo schermo prima di ogni avvio",
  ["with examples"] = "con esempi",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "scrive i tipi ---@param e ---@return che LuaLS deduce (i percorsi: file o directory)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "scrivi la documentazione col sito aperto in un browser: si ricarica al salvataggio",
  ["write the types LuaLS infers into src/"] = "scrive in src/ i tipi che LuaLS deduce",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} errore/i di lint nel programma: correggili, o --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} avviso/i di lint nel programma: `luna lint` li mostra",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file}: una traduzione senza il suo originale ({original} non esiste)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file}: scritto nella lingua del sito ({language}); l'originale è {original}",
  ["{key}: must be a URL (https://…)"] = "{key}: deve essere un URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key}: deve essere un intero da 1 a 10000",
  ["{key}: must be allow, warn or deny"] = "{key}: deve essere allow, warn o deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key}: deve essere keep o un numero di spazi fino a 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key}: deve essere keep, fixed(N), min(N) o max(N), N fino a 10000",
  ["{key}: must be one of {values}"] = "{key}: deve essere uno di {values}",
  ["{key}: must be true or false"] = "{key}: deve essere true o false",
  ["{key}: no such lint or group"] = "{key}: lint o gruppo inesistente",
  ["{name} is an internal luna module"] = "{name} è un modulo interno di luna",
  ["{name} is internal to @std.{owner}"] = "{name} è interno a @std.{owner}",
  ["{name} is not a task"] = "{name} non è un task",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} esiste solo dentro luna (luna run); non può andare in un binario",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark in {files} file, {failed} falliti ({seconds} s)",
  ["{n} file"] = { one = "{n} file", other = "{n} file" },
  ["{n} file changed"] = { one = "{n} file cambiato", other = "{n} file cambiati" },
  ["{n} module"] = { one = "{n} modulo", other = "{n} moduli" },
  ["{n} test file"] = { one = "{n} file di test", other = "{n} file di test" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} test in {files} file: {passed} superati, {failed} falliti{others} ({seconds} s)",
  ["{path} changed"] = "{path} mutato",
  ["{path} changed while luna formatted it: left as it is"] =
  "{path} è cambiato mentre luna lo formattava: lasciato com'è",
  ["{path} created"] = "{path} creato",
  ["{path} is already a project (it has a {file})"] = "{path} è già un progetto (ha un {file})",
  ["{path} is already inside the project at {project}"] = "{path} è già dentro il progetto in {project}",
  ["{path} is not a file or a directory"] = "{path} non è un file né una directory",
  ["{path} is not luna's and says another style for: {keys}"] =
  "{path} non è di luna e indica un altro stile per: {keys}",
  ["{path} is not under {root}, the project of the first file"] = "{path} non è in {root}, il progetto del primo file",
  ["{path} leads out of the site's directory"] = "{path} esce dalla cartella del sito",
  ["{path} removed"] = "{path} rimosso",
  ["{path}: does not parse: left as it is"] = "{path}: non si legge: lasciato com'è",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path}: formattato, non compilerebbe o farebbe altro: lasciato com'è",
  ["{path}: formatting it again kept changing it: left as it is"] =
  "{path}: riformattarlo lo cambiava ancora: lasciato com'è",
  ["{path}: no such Lua file"] = "{path}: file Lua inesistente",
  ["{path}: not a directory"] = "{path}: non è una directory",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path}: nulla da documentare (un modulo è ciò che il suo file restituisce)",
  ["{tool} is run by the backend, before the command line"] = "{tool} lo esegue il backend, prima della riga di comando",
  ["task {name} is already running: {path}"] = "il task {name} è già in esecuzione: {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "gli argomenti dopo -- richiedono un task che esegua qualcosa, non un gruppo",
  ["must be one line without control characters"] = "deve essere una sola riga senza caratteri di controllo",
  ["names and values cannot contain a NUL character"] = "nomi e valori non possono contenere un carattere NUL",
  ["a file path has no empty, . or .. part"] = "un percorso non ha parti vuote, . o ..",
  ["a file path is relative, as data/table.txt"] = "un percorso di file è relativo, come data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "un nome di modulo: identificatori con punti, tools.names",
  ["env needs a variable name, as env:HOME"] = "env richiede un nome di variabile, come env:HOME",
  ["exit code {code}"] = "uscita {code}",
  ["must be a string or false"] = "deve essere una stringa o false",
  ["net takes no value"] = "net non ha valore",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "non è un permesso: usa net, run:<nome>, env:<NOME> o read:<percorso>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read richiede un percorso assoluto, come read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run vuole un nome di programma, come run:docker",
  ["the build script {path} does not exist"] = "lo script di build {path} non esiste",
  ["the content of a file is a string"] = "il contenuto di un file è una stringa",
  ["the module {name} is generated twice"] = "il modulo {name} è generato due volte",
  ["the names luna and std are luna's"] = "i nomi luna e std sono di luna",
  ["the source of a module is a string"] = "il sorgente di un modulo è una stringa",
  ["{script} ended before it finished ({how})"] = "{script} è finito prima del tempo ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ richiede uno script di build che generi file (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "modelli di @build/ e dei sorgenti non si mescolano in una chiamata",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "il modulo {name} è generato da build.lua ed è anche un sorgente: {path}",
  ["an environment variable's name is a string"] = "il nome di una variabile d'ambiente è una stringa",
  ["an input is the path of a file"] = "un input è il percorso di un file",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} non è disponibile in build.lua, che gira in una sandbox",
  ["use build.env(name)"] = "usa build.env(nome)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua non può caricare bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "non è permesso scrivere {path}: build.lua scrive solo in build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "lascia che build.lua scarichi (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programmi consentiti; senza valore: tutti",
  ["variables build.lua may read; bare: any"] = "variabili consentite; senza valore: tutte",
  ["paths build.lua may read; bare: any"] = "percorsi consentiti; senza valore: tutti",
  ["give build.lua every permission"] = "dà a build.lua tutti i permessi",
  ["never ask for a permission: refuse it"] = "non chiede permessi: rifiuta",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} chiede accesso {kind} a \"{target}\".",
  ["{script} requests {kind} access."] = "{script} chiede accesso {kind}.",
  ["Requested by `{api}` at {where}."] = "Richiesto da `{api}` in {where}.",
  ["Learn more at: luna --explain E1102"] = "Per saperne di più: luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Riesegui con {flag} per evitare questa domanda.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "Consentire? [y/n/A] (y = sì; n = no, negare; A = consentire tutti i permessi {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Risposta non valida: scrivi y, n o A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} richiede accesso {kind}{target} (E1102): passa {flag}, o aggiungi \"{entry}\" ad allow in [build] di Luna.toml",
  [" to {target}"] = " a {target}",
  ["archiving {what} failed (see the error above)"] = "archiviazione di {what} fallita (vedi l'errore sopra)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] =
  "build.cc vuole una tabella, come { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc: std è un nome, come c11 o c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable vuole una tabella, come { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "il nome di modulo {name} è usato due volte in build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "il modulo nativo {name} di build.lua non si carica qui (E1108): benchmark e doctest non lo caricano",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call}: objects è la lista data da build.cc o build.archive",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call}: il nome è fatto di lettere, cifre, _ . + e -",
  ["{call}: {field} is a list of strings"] = "{call}: {field} è una lista di testi",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch vuole una tabella, come { url = \"https://…\", sha256 = \"<64 cifre hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch accetta un URL http, https o file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch: extract è true, o { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install prende un file del progetto, o uno che lo script ha fatto o scritto in build.out: {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run esegue luna, un programma dello script, o uno concesso da run:<nome>",
  ["build.run takes its options as a table"] = "build.run prende le opzioni come una tabella",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run: cwd è una cartella del progetto o di build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "installato {files} in {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] = "il file di {url} ha l'hash {got}, non {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] =
  "questo progetto non ha un ingresso Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "questo progetto non ha ingresso Lua ([build] entry = false) né build script",
  ["{program} is not on PATH"] = "{program} non è nel PATH",
  ["@std.build exists only in build.lua"] = "@std.build esiste solo in build.lua",
  ["The program runs with your rights, outside the sandbox."] =
  "Il programma gira con i tuoi diritti, fuori dal sandbox.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call}: il flag {flag} non è consentito (E1103): potrebbe leggere o scrivere un file",
  ["{call}: a library is a name, as m or pthread (E1103)"] = "{call}: una libreria è un nome, come m o pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call}: un percorso è una stringa senza byte NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call}: {path} è un link, e build.lua non scrive attraverso i link (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call}: il modo è una stringa (E1103)",
  ["a name has no control characters"] =
  "un nome non ha caratteri di controllo",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "la copia dell'editor di ciò che build.lua ha fatto non è scritta: {path} è un link o non una directory",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install non scrive attraverso un link: {path} lo è (o non è una directory)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "il binario non viene scritto attraverso un link: {path} lo è (o non è una directory)",
  ["the module name {name} clashes with {other} in build.lua"] =
  "il nome di modulo {name} è in conflitto con {other} in build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call}: un sorgente è un file C o C++ (.c, .cc, .cpp, .cxx), mai assembly né un header: {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call}: il codice di {path} ha {directive}, che legge un file o crea altre direttive (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH è un numero intero di secondi tra 0 e {max}, non \"{value}\" (E1113)",
  ["a dependency name cannot be empty"] = "un nome di dipendenza non può essere vuoto",
  ["a table needs exactly one of version and commit"] = "una tabella vuole esattamente una tra version e commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit deve avere da 7 a 40 cifre esadecimali",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "deve essere un tag di versione come v1.2.0 (o una tabella con commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: un nome git è <host>/<proprietario>/<repository>",
  ["{name}: leave out the .git suffix"] = "{name}: togli il suffisso .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: il percorso deve avere componenti di lettere, cifre, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: scrivi il nome senza schema (github.com/proprietario/repo)",
  ["no version of {name} satisfies every requirement:"] = "nessuna versione di {name} soddisfa tutti i requisiti:",
  ["{from} wants {requirement}"] = "{from} vuole {requirement}",
  ["none"] = "nulla",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} non ha versioni per {requirement} (disponibili: {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "i requisiti delle dipendenze si cambiano la scelta a vicenda",
  ["{package} gives the module {module}, a name of @std"] = "{package} dà il modulo {module}, un nome di @std",
  ["the module {module} is given by {first} and by {second}"] = "il modulo {module} è dato da {first} e da {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] di Luna.toml non è modificabile: {why}",
  ["a git package needs a commit"] = "un pacchetto git vuole un commit",
  ["invalid name"] = "nome non valido",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "è scritta inline o con chiavi a punti; scrivi una tabella [dependencies]",
  ["line {n} has text after the value"] = "la riga {n} ha testo dopo il valore",
  ["line {n} is not a key and a value"] = "la riga {n} non è una chiave e un valore",
  ["line {n}: a value on one line was expected"] = "riga {n}: era atteso un valore su una riga",
  ["modules must be an array of strings"] = "modules deve essere un array di stringhe",
  ["package must be an array of tables"] = "package deve essere un array di tabelle",
  ["requires must be an array of strings"] = "requires deve essere un array di stringhe",
  ["the package appears twice"] = "il pacchetto compare due volte",
  ["the table appears twice"] = "la tabella compare due volte",
  ["tree must be h1: and a base64 sha256"] = "tree deve essere h1: e uno sha256 in base64",
  ["version must be a string"] = "version deve essere stringa",
  ["version {version} is not one luna knows (it knows {known})"] =
  "luna non conosce la versione {version} (conosce {known})",
  ["{file}: {problem}"] = "{file}: {problem}",
  ["{text}: expected <name> <requirement>"] = "{text}: atteso <nome> <requisito>",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "l'albero nella cache {dir} ha hash {actual}, non {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] = "{path}: un nome con a capo non può stare in un albero",
  ["{tree} is not in the cache"] = "{tree} non è nella cache",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} va scaricato e --offline (o LUNA_OFFLINE=1) vieta la rete",
  ["{url}: HTTP {status}"] = "{url}: HTTP {status}",
  ["{url}: only https is allowed"] = "{url}: è permesso solo https",
  ["{url}: the archive cannot be extracted: {error}"] = "{url}: l'archivio non si può estrarre: {error}",
  ["{url}: too many redirects"] = "{url}: troppi reindirizzamenti",
  ["{url}: {error}"] = "{url}: {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "nessun commit {prefix}: con un hash corto si trovano solo i commit a cui punta un tag o un ramo; usa le 40 cifre",
  ["the commit {prefix} is ambiguous"] = "il commit {prefix} è ambiguo",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} non è un host da cui luna sappia scaricare archivi (GitHub, GitLab, Forgejo e Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} non annuncia HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} non ha il commit {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) non è nella cache e --offline (o LUNA_OFFLINE=1) vieta la rete",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version}: i file serviti dall'host hanno hash {actual} e Luna.lock fissa {expected}",
  ["{name}: no such repository ({url})"] = "{name}: il repository non esiste ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url}: non è un repository git (la risposta non è il protocollo HTTP smart di git)",
  ["a git repository at a commit"] = "un repository git a un commit",
  ["never use the network (an error for what must be fetched)"] = "non usa mai la rete (errore se serve scaricare)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "nessun Luna.toml qui o sopra: esegui `luna add` in un progetto (luna init ne crea uno)",
  ["note:"] = "nota:",
  ["nothing to change"] = "niente da cambiare",
  ["the latest tag of a git repository"] = "l'ultimo tag di un repository git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} non ha tag semver: fissato al ramo predefinito a {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} è già una dipendenza (luna add {name}@latest la aggiorna)",
  ["{name} is named twice"] = "{name} compare due volte",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name}: l'albero dà moduli diversi da Luna.lock ({actual} invece di {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ vuole una versione, un commit o latest",
  ["{package} already gives the module {module}"] = "{package} dà già il modulo {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} non è un tag di versione né un commit",
  ["not empty or 0: no network, only the cache"] = "non vuoto né 0: niente rete, solo la cache",
  ["Luna.lock is not in luna's form"] = "Luna.lock non ha la forma di luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "a Luna.lock manca una dipendenza di Luna.toml: esegui luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Allinea Luna.toml e Luna.lock al codice",
  ["add, remove and check what the code needs"] = "aggiunge, toglie e controlla ciò che serve al codice",
  ["and {n} more"] = "e altri {n}",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "non cambia nulla: elenca cosa cambierebbe, esce con 1 se qualcosa cambierebbe",
  ["for CI: change nothing, fail if anything would change"] =
  "per la CI: non cambia nulla, fallisce se qualcosa cambierebbe",
  ["luna tidy would change {n} thing(s)"] = "luna tidy cambierebbe {n} cosa/e",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "nessun Luna.toml qui o sopra: esegui `luna tidy` in un progetto (luna init ne crea uno)",
  ["nothing requires it"] = "niente lo richiede",
  ["required at {place}"] = "richiesto in {place}",
  ["the module {module} is required but no dependency gives it"] =
  "il modulo {module} è richiesto ma nessuna dipendenza lo dà",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] =
  "{api} richiede accesso {kind}{target} (E1102): passa {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "lo specchio delle dipendenze non si scrive attraverso un link: {path} lo è (o non è una directory)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "un altro luna (processo {pid}) sta cambiando le dipendenze di questo progetto; atteso {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml non è TOML valido",
  ["the result would not be valid TOML ({why})"] = "il risultato non sarebbe TOML valido ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "il risultato non direbbe ciò che si voleva (un [dependencies] in una stringa multiriga?)",
  ["must not contain control characters, quotes or backslashes"] =
  "non può contenere caratteri di controllo, virgolette o backslash",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name}: la versione, il commit o il requisito ha un carattere che non si può scrivere in Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "le dipendenze richiedono più di {max} pacchetti: luna smette di risolverle",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dipendenze sembrano inutilizzate e nessuna è rimossa: il codice richiede moduli con un nome che luna non sa leggere:",
  ["kept: {names}"] = "resta: {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "il build.lua di {package} genera il modulo {module}, {why}",
  ["the project's build.lua"] = "il build.lua del progetto",
  ["a name that {who} has"] = "un nome che {who} ha",
  ["a name of @std, luna or Lua"] = "un nome di @std, luna o Lua",
  ["which is not under a name the package owns ({names})"] = "che non è sotto un nome del pacchetto ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS: {entry} non è host=<base http locale>",
  ["{first} and {second} both generate the file {path}"] = "{first} e {second} generano lo stesso file {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] =
  "impossibile garantire il mirror delle dipendenze: {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "la cache è privata del suo utente: {path} è un link, è di qualcun altro o chiunque può scriverci; correggi proprietario e permessi, o imposta LUNA_CACHE_DIR su una tua directory",
  ["commit must be 40 hexadecimal digits"] = "commit deve essere di 40 cifre hex",
  ["line {n}: {name} is written twice"] = "riga {n}: {name} duplicato",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "le dipendenze: <host>/<percorso>, con @versione, @commit o @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} non è <host>/<percorso>, il nome di un repository git",
  ["a git repository, in the 1.x series"] = "un repository git, della serie 1.x",
  ["name its source: luna add <host>/<path>"] = "indica la sorgente: luna add <host>/<percorso>",
  ["Add dependencies: git repositories"] = "Aggiunge dipendenze: repository git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Avvia il REPL: Lua che scrivi, con i suoi risultati",
  ["interrupted"] =
  "interrotto",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "cronologia non scritta: le voci di questa sessione si perdono ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help per l'aiuto",
  ["search"] =
  "cerca",
  ["no match"] =
  "nessuno",
  ["{usage} needs an argument"] =
  "{usage} richiede un argomento",
  ["{name} is not loaded"] =
  "{name} non è caricato",
  ["no module is loaded from the project"] =
  "nessun modulo del progetto è caricato",
  ["reloaded: {names}"] =
  "ricaricato: {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "i moduli nativi di build.lua non si possono richiedere nel REPL ({names}): luna non carica oggetti condivisi",
  ["no welcome and no goodbye"] =
  "senza benvenuto né saluto",
  ["(error without a message)"] =
  "(errore senza messaggio)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "ferma una voce dopo questi secondi (predefinito: nessun limite)",
  ["July 20, 1969 A.D."] =
  "20 luglio 1969 d.C.",
  ["Here Men from the Planet Earth"] =
  "Qui uomini del pianeta Terra",
  ["First set Foot upon the Moon"] =
  "posero per primi piede sulla Luna",
  ["We came in Peace for all Mankind"] =
  "Siamo venuti in pace per tutta l'umanità",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help per l'aiuto · Ctrl-D per uscire",
  ["{years} years ago today"] =
  "{years} anni fa, oggi",
  ["Mission complete. Safe travels, astronaut."] =
  "Missione compiuta. Buon viaggio, astronauta.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, abbiamo avuto un problema. Buon viaggio, astronauta.",
  ["Keys"] =
  "Tasti",
  ["move along the line"] =
  "muove lungo la riga",
  ["move by word"] =
  "per parola",
  ["cut a word, to the start, to the end"] =
  "taglia una parola, all'inizio, alla fine",
  ["paste what was cut"] =
  "incolla il tagliato",
  ["add a line"] =
  "riga nuova",
  ["complete"] =
  "completa",
  ["history that starts with what is typed"] =
  "cronologia che inizia con quanto scritto",
  ["search the history"] =
  "cerca nella cronologia",
  ["clear the screen"] =
  "pulisce lo schermo",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "cancella l'input, ferma ciò che gira, o esce con riga vuota",
  ["quit on an empty line"] =
  "esce con riga vuota",
  ["Commands"] =
  "Comandi",
  ["this help"] =
  "questo aiuto",
  ["the documentation of a name"] =
  "la documentazione di un nome",
  ["run a file in the session"] =
  "esegue un file nella sessione",
  ["forget a module, or every project module"] =
  "dimentica un modulo, o tutti quelli del progetto",
  ["a new session"] =
  "nuova sessione",
  ["quit"] =
  "esce",
  ["a host serves this project already"] =
  "un host serve già questo progetto",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Aggiunge librerie lato luna al progetto del ponte (luna add)",
  ["added [bridge] to {path}"] =
  "[bridge] aggiunto a {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compila un binario luna con solo ciò che il ponte usa",
  ["built {path} ({count} @std modules)"] =
  "compilato {path} ({count} moduli @std)",
  ["kept {path} as is"] =
  "{path} intatto",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "nessun Luna.toml qui né sopra: esegui prima `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "ricarica i moduli lato luna quando cambiano e registra ogni chiamata",
  ["run in the background (the log is in the host's directory)"] =
  "gira in background (il log è nella cartella dell'host)",
  ["Run luna beside an engine that embeds Lua"] =
  "Esegue luna accanto a un motore che incorpora Lua",
  ["Run the host for the project in the current directory"] =
  "Esegue l'host del progetto della cartella corrente",
  ["the build for {target} failed"] =
  "build per {target} fallita",
  ["the dependencies, as luna add takes them"] =
  "le dipendenze, come le prende luna add",
  ["the engine's project (default: the current directory)"] =
  "il progetto del motore (predefinito: la cartella corrente)",
  ["the host did not start: {message} (its log: {log})"] =
  "l'host non è partito: {message} (il suo log: {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "l'SDK, [bridge] e bridge/ in game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "il target, ripetibile (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Scrive l'SDK nel progetto di un motore",
  ["wrote {path}"] =
  "scritto {path}",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (predefinito), grouped, dot, json, svg o treemap (cosa aggiunge ogni modulo)",
  ["for svg: down (default), right or radial"] = "per svg: down (predefinito), right o radial",
  ["for svg: box (default) or dot"] = "per svg: box (predefinito) o dot",
  ["write there (default: standard output)"] = "scrive lì (predefinito: l'output standard)",
  ["expand @std: its modules, internal parts and native cores"] =
  "espande @std: i suoi moduli, parti interne e nuclei nativi",
  ["the packages of Luna.lock, not the modules"] = "i pacchetti di Luna.lock, non i moduli",
  ["what each module adds to a binary, and what removing it saves"] =
  "cosa ogni modulo aggiunge a un binario, e cosa risparmia rimuoverlo",
  ["for --sizes: os/arch (default: the host)"] = "per --sizes: os/arch (predefinito: l'host)",
  ["for --sizes: what to optimize for (default: speed)"] = "per --sizes: cosa ottimizzare (predefinito: speed)",
  ["only what a module depends on and what uses it"] = "solo ciò da cui un modulo dipende e ciò che lo usa",
  ["cut the tree at N levels"] = "taglia l'albero a N livelli",
  ["the project's modules as a tree"] = "i moduli del progetto come albero",
  ["a picture of the modules"] = "un'immagine dei moduli",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "Il grafo viene dai require letterali che luna build trova nel bytecode; nulla viene eseguito.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} non è nel grafo di questo programma (le parti di @std si vedono con --std)",
  ["--layout and --style are for --format svg"] = "--layout e --style sono per --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps mostra i pacchetti: niente file, --sizes, --focus, --std o --depth",
  ["--deps is shown as tree, dot or json"] = "--deps si mostra come tree, dot o json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} scrive un'immagine: usa -o <file> o reindirizza l'output",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps richiede un progetto: nessun Luna.toml qui o sopra",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "né file di input né Luna.toml qui o sopra: passa un file (luna graph app.lua) o crea un progetto (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "questo progetto non ha un ingresso Lua ([build] entry = false): passa un file (luna graph src/app.lua)",
  ["no dependencies"] = "nessuna dipendenza",
  ["modules"] = "moduli",
  ["cycles"] = "cicli",
  ["runtime (the Lua VM): {size}"] = "runtime (la VM di Lua): {size}",
  ["modules: {size}"] = "moduli: {size}",
  ["depends on"] = "dipende da",
  ["nothing"] = "niente",
  ["project"] = "progetto",
  ["packages"] = "pacchetti",
  ["what each module adds to a binary"] = "cosa ogni modulo aggiunge a un binario",
  ["line {n}"] = "riga {n}",
  ["As a tree"] = "Come albero",
  ["write failed: {error}"] = "non scritto: {error}",
  ["own size"] = "dimensione",
  ["if removed"] = "se rimosso",
  ["The module graph"] = "Grafo dei moduli",
  ["non-literal requires"] = "require non letterali",
  ["what each module, @std's too, adds to a binary"] = "cosa aggiunge ogni modulo, anche @std, al binario",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Mostra i moduli: albero, immagine, DOT o JSON",
  ["used by"] = "usato da",
  ["built {name} in {seconds} s"] = "fatto {name} in {seconds} s",
  ["built {made}"] = "fatto {made}",
  ["in {into}"] = "in {into}",
  ["{n} target"] = { one = "{n} target", other = "{n} target" },
  ["{n} object"] = { one = "{n} oggetto", other = "{n} oggetti" },
  ["build.summary takes a table with at least made = \"…\""] =
  "build.summary accetta una tabella con almeno made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary: message nomina {name}, che non è un campo",
  ["resolve"] = "risolvi",
  ["compile"] = "compila",
  ["link"] = "link",
  ["compile runtime"] = "compila runtime",
  ["compile {module} ◆"] = "compila {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary: {field} non può essere vuoto",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary: {field} deve essere un intero (0 o più)",
  ["build.summary: {field} must be text"] = "build.summary: {field} deve essere testo",
  ["build.summary: {field} is not a field"] = "build.summary: {field} non è un campo",
  ["build.summary is called once"] = "build.summary: una sola chiamata",
  ["generated"] = "generato",
  ["not fetched"] = "non scaricato",
  ["some dependencies are not fetched: luna tidy fetches them"] =
  "alcune dipendenze non sono state scaricate: luna tidy le scarica",
  ["not in Luna.lock"] = "non è in Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} è un modulo del programma: -o sovrascriverebbe il tuo codice",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t e -O servono per --sizes (e --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml ha [dependencies] ma non c'è Luna.lock: esegui luna tidy per risolverle e fissarle",
  ["a module name may only hold letters, digits, _, . and -"] =
  "un nome di modulo ammette solo lettere, cifre, _, . e -",
}
