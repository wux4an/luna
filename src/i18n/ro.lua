-- luna in Romanian: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- citește un program din stdin, care e un terminal: dați-i un program printr-un pipe, sau rulați luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e cere codul de executat: luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "rulează cod Lua din linia de comandă (`luna -` îl citește din stdin): luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (poate {name}?)",
  ["(an empty git repository)"] = "(un depozit git gol)",
  [", {n} skipped"] = ", {n} omise",
  [", {n} todo"] = ", {n} rest",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check și --fix cer un proiect (un Luna.toml aici sau mai sus)",
  ["--clear needs --watch"] = "--clear cere --watch",
  ["--watch cannot watch standard input"] = "--watch nu urmărește intrarea standard",
  ["--port needs --serve"] = "--port cere --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o cere o singură țintă ({n} date): cu mai multe, fiecare binar e <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 fișiere odată, 10 s fiecare",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Un runtime Lua 5.1 și toolchain-ul lui într-un singur binar static.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Un nume este al proiectului, apoi din @std; cere un proiect. Fișierele și @std merg oriunde. Vezi internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Cere unul: `luna doc <nume>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Cere unul: `luna doc @std.fs.read`. Toată documentația luna, ca site: `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilator C (driver Clang complet)",
  ["C++ compiler"] = "Compilator C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Verifică codul Lua: erori și stil (precum Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compilează un program Lua, sau proiectul, în executabile statice",
  ["Contents"] = "Cuprins",
  ["Contents of this page"] = "Pe această pagină",
  ["Copy and transform object files"] = "Copiază și transformă fișiere obiect",
  ["Create a project (Luna.toml, src/, tests/)"] = "Creează un proiect (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Creează și modifică biblioteci statice",
  ["Deprecated"] = "Învechit",
  ["Description"] = "Descriere",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "Diagnosticele sunt cele ale luna lint (coduri, niveluri, [lint] din Luna.toml), iar formatarea e cea a luna fmt. Vezi docs/start/editors.md pentru fiecare editor.",
  ["Display the structure of an ELF file"] = "Afișează structura unui fișier ELF",
  ["Make Windows import libraries"] = "Creează biblioteci de import",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documentează proiectul din Lua adnotat (sau arată un nume)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Unelte integrate (aceleași argumente ca echivalentele LLVM/binutils)",
  ["Errors"] = "Erori",
  ["Every documented name"] = "Nume documentate",
  ["Existing files are never overwritten."] = "Nu suprascrie fișiere existente.",
  ["Extends {types}"] = "Extinde {types}",
  ["Fields"] = "Câmpuri",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] = "Formatează codul Lua în stilul luna ([fmt] din Luna.toml)",
  ["Found in the code"] = "În cod",
  ["Functions"] = "Funcții",
  ["Generate the index of a static library"] = "Generează indexul unei biblioteci statice",
  ["Guides"] = "Ghiduri",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "Într-un director caută test_*.lua și *_test.lua, recursiv și fără a intra în directoare ascunse; un fișier dat explicit rulează chiar dacă nu se potrivește. Fiecare fișier rulează în propriul proces, ca la `luna run`.",
  ["Index"] = "Index",
  ["Language"] = "Limba",
  ["List the symbols of an object file"] = "Listează simbolurile unui fișier obiect",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS n-a terminat în {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS a eșuat (codul {code}): {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS nu e instalat în {path} (compilați luna cu xmake)",
  ["LuaLS's report cannot be read: {message}"] = "raportul LuaLS e ilizibil: {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, un fișier pe modul, în [doc] output",
  ["Mentioned in:"] = "Menționat în:",
  ["Menu"] = "Meniu",
  ["Metamethods"] = "Metametode",
  ["Methods"] = "Metode",
  ["Modules"] = "Module",
  ["Nothing matches the search."] = "Nimic nu se potrivește.",
  ["Nothing to document here yet."] = "Încă nimic de documentat aici.",
  ["Operators"] = "Operatori",
  ["Other"] = "Altele",
  ["Parameter"] = "Parametru",
  ["Parameters"] = "Parametri",
  ["Programs"] = "Programe",
  ["Re-exports"] = "Reexportate",
  ["Remove symbols and debug information"] = "Elimină simbolurile și depanarea",
  ["Returns"] = "Întoarce",
  ["Returns nil, a message and a code."] = "Întoarce nil, un mesaj și un cod.",
  ["Returns nil, a message and a code: {codes}."] = "Întoarce nil, un mesaj și un cod: {codes}.",
  ["Run a Lua script, or the project's entry"] = "Rulează un script Lua, sau intrarea proiectului",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Rulează sarcinile proiectului ([tasks] din Luna.toml)",
  ["Run the tests (@std.test)"] = "Rulează testele (@std.test)",
  ["Search"] = "Caută",
  ["Search names, text or signatures (string -> integer)"] = "Caută nume, text sau semnături (string -> integer)",
  ["Search the documentation"] = "Caută în documentație",
  ["See also: {names}"] = "Vezi și: {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Servește editoarele: LuaLS cu lint-urile și stilul luna",
  ["Show the version (also -V, --version)"] = "Afișează versiunea (și -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "afișează toate câmpurile build-ului: commit, Lua, LLVM, țintă",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Tăceți un loc cu un comentariu: ---@diagnostic disable-next-line: <name>. Nivelurile proiectului în [lint.levels] din Luna.toml.",
  ["Site"] = "Site",
  ["Skip to the content"] = "Sari la conținut",
  ["Switch to the dark theme"] = "Treci la tema întunecată",
  ["Switch to the light theme"] = "Treci la tema luminoasă",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "Uneltele integrate răspund și la propriul nume: cu un link `cc -> luna`, `cc hello.c` e același lucru cu `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "Căutarea cere JavaScript; indexul listează toate numele.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "Stilul e cel al luna (2 spații, 120 coloane, ghilimele duble) cu [fmt] din Luna.toml deasupra: orice opțiune a formatorului, după nume. Vezi internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Această pagină nu este încă tradusă.",
  ["Type"] = "Tip",
  ["Types"] = "Tipuri",
  ["Values"] = "Valori",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Fără fișier de intrare, compilează proiectul (cel mai apropiat Luna.toml în sus): intrarea, directorul de ieșire, optimizarea și țintele vin din secțiunea [build], iar opțiunile le înlocuiesc.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}): `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` e în Topics din {module}, care nu are acest element",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` e privat: documentația unui element public îl leagă, și nu are pagină",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` nu numește nimic cunoscut de documentația proiectului sau @std",
  ["a file, in the terminal (in a project or not)"] = "un fișier, în terminal (într-un proiect sau nu)",
  ["a message has a bad Content-Length: {value}"] = "un mesaj are un Content-Length greșit: {value}",
  ["a message has no Content-Length header"] = "un mesaj nu are antetul Content-Length",
  ["a message's header is too long"] = "antetul unui mesaj e prea lung",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "un nume (greet.hello, User:greeting, @std.fs.read), @std (modulele sale) sau fișiere Lua",
  ["a name of @std"] = "un nume din @std",
  ["a project in ./hello"] = "un proiect în ./hello",
  ["a script and its arguments"] = "un script și argumentele lui",
  ["a small binary of app.lua"] = "un binar mic din app.lua",
  ["a task, after its depends"] = "o sarcină, după depends",
  ["a task, with arguments for it"] = "o sarcină, cu argumente pentru ea",
  ["alias"] = "alias",
  ["allow (silence) a lint, a code or a group"] = "permite (tace) un lint, cod sau grup",
  ["also what is private (_name, ---@private, ---@package)"] = "și ce e privat (_nume, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] = "aplică corecturile sigure, apoi raportează restul",
  ["arguments after -- need exactly one task name"] = "argumentele de după -- cer un singur nume de sarcină",
  ["cannot read {path}"] = "nu citesc {path}",
  ["class"] = "clasă",
  ["code {code}"] = "codul {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "culori chiar fără terminal (0-3: deloc, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] =
  "compilarea {what} a eșuat: {file} (vezi eroarea de mai sus)",
  ["copy as Markdown"] = "copiază ca Markdown",
  ["copy the link"] = "copiază linkul",
  ["created project {name} in the current directory"] = "proiectul {name} creat în directorul curent",
  ["created project {name} in {path}"] = "proiectul {name} creat în {path}",
  ["dependency cycle: {path}"] = "ciclu de dependențe: {path}",
  ["do not ask the linter about the failures"] = "nu întreba linterul despre eșecuri",
  ["do not create a git repository"] = "nu crea un depozit git",
  ["do not lint the program before compiling it"] = "nu verifica programul înainte de compilare",
  ["docs from {type}"] = "docs din {type}",
  ["documented"] = "documentat",
  ["does not exist: {path}"] = "nu există: {path}",
  ["embedded: {files}, {size}"] = "încorporate: {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "a ieșit cu codul {code}",
  ["exited with {how}"] = "a ieșit cu {how}",
  ["exited without reporting ({how})"] = "a ieșit fără raport ({how})",
  ["expected an error ({text}), but there was none"] = "se aștepta o eroare ({text}), nu a fost",
  ["expected an error with {text}, got {got}"] = "se aștepta o eroare cu {text}, a venit {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] =
  "explică un cod de eroare, avertisment, lint (E0101, L2050)",
  ["failures:"] = "eșecuri:",
  ["field"] = "câmp",
  ["files and directories (default: the project)"] = "fișiere și directoare (implicit: proiectul)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "fișiere și directoare (implicit: proiectul); - formatează stdin în stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] =
  "fișiere în paralel (implicit: jobs din [test], sau nuclee)",
  ["fix what can be fixed safely"] = "corectează ce e sigur",
  ["for CI: exit 1 when a file is not formatted"] = "pentru CI: iese cu 1 dacă un fișier nu e formatat",
  ["found by the linter: {code} {name}: {message}"] = "găsit de linter: {code} {name}: {message}",
  ["from {type}"] = "din {type}",
  ["function"] = "funcție",
  ["guide"] = "ghid",
  ["has nothing to run: set script, luna or depends"] = "nu rulează nimic: setați script, luna sau depends",
  ["how much of the public API has docs and examples, per module"] =
  "cât din API-ul public are documentație și exemple, pe modul",
  ["invalid define '{define}'"] = "define invalid '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nume de pachet invalid {name}: trebuie să urmeze [a-z][a-z0-9_-]* (cel mult 64 de caractere)",
  ["invalid pattern {pattern}"] = "tipar invalid {pattern}",
  ["invalid target: {target}"] = "țintă invalidă: {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "formatul său de bytecode Lua ({bits} biți, {endian}-endian) diferă de al gazdei; țintă încă nesuportată",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "continuă: după prima rulare, rulează din nou fișierele de test care încarcă un fișier schimbat (și cele noi)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "oprește un fișier după atâtea secunde, 0 = niciodată (implicit: timeout din [test], sau 60)",
  ["killed by signal {signal}"] = "oprit de semnalul {signal}",
  ["link failed (see the error above)"] = "legarea a eșuat (vezi eroarea de sus)",
  ["linking {what} failed (see the error above)"] = "legarea {what} a eșuat (vezi eroarea de sus)",
  ["list every lint: code, name, group, default level"] = "listează fiecare lint: cod, nume, grup, nivel",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std răspunde în terminal și nu scrie niciun site; pentru documentația luna ca site, folosește luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc are nevoie de un proiect aici (un Luna.toml aici sau deasupra); fișierele și @std merg oriunde",
  ["luna doc serves localhost only"] = "luna doc servește doar localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc primește fișiere Lua sau un nume; nu ambele, nici mai multe nume",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc: site servit la http://localhost:{port}/ (Ctrl-C îl oprește)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc: {count} adnotare(ări) scrisă(e) în {files} fișier(e); rămân {left} (fără tip dedus de LuaLS)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc: {count} valoare(i) de exemplu rescrise",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc: {count} fișier(e) în {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc: {count} pagină(i) în {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt ar schimba acest fișier de la această linie",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt: {changed} din {total} fișiere formatate",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt: {changed} din {total} fișiere s-ar schimba",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint: {count} corecturi în {files} fișiere",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint: {errors} erori, {warnings} avertismente în {files} fișiere",
  ["luna lsp: LuaLS stopped; restart the language server"] = "luna lsp: LuaLS s-a oprit; repornește serverul de limbaj",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp: Luna.toml: {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "documentația luna nu este instalată în {dir}; rulează xmake pentru a o construi",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "limba lui luna: en, es, pt, fr, it, ro, ca (implicit: LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna: aplică fixul pentru {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna: turul documentației luna este la http://localhost:{port}/ (Ctrl-C îl oprește)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "face eroare un lint, cod sau grup (-D warnings: toate avert.)",
  ["md (one file per module and type) or json (the model)"] = "md (un fișier pe modul și tip) sau json (modelul)",
  ["method"] = "metodă",
  ["module"] = "modul",
  ["module not found: {name}"] = "modul negăsit: {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "trebuie să fie MAJOR.MINOR.PATCH (ex. 0.1.0)",
  ["must be a colour as #rrggbb"] = "trebuie să fie o culoare #rrggbb",
  ["must be a non-empty array of strings"] = "trebuie să fie o listă de texte nevidă",
  ["must be a relative path inside the project, without . or .. components"] =
  "trebuie să fie o cale relativă în proiect, fără componente . sau ..",
  ["must be a string"] = "trebuie să fie text",
  ["must be a table"] = "trebuie tabel",
  ["must be a table of strings"] = "trebuie să fie un tabel de texte",
  ["must be a whole number of seconds, 0 or more"] = "trebuie un număr întreg de secunde, 0 sau mai mult",
  ["must be a whole number, 0 or more"] = "trebuie să fie un întreg, 0 sau mai mult",
  ["must be an array of strings"] = "trebuie să fie un array de texte",
  ["must be luna or system"] = "trebuie: luna sau system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "trebuie să fie en, es, pt, fr, it, ro sau ca",
  ["must be speed, size or debug"] = "trebuie speed, size sau debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] =
  "trebuie să respecte [a-z0-9][a-z0-9_:-]* (cel mult 64 de caractere)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "trebuie să urmeze [a-z][a-z0-9_-]* (maxim 64 de caractere)",
  ["native module not installed: @std.{name} (missing {path})"] = "modul nativ neinstalat: @std.{name} (lipsește {path})",
  ["next steps:"] = "apoi:",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "niciun Luna.toml aici sau mai sus: fără căi, luna fmt lucrează pe un proiect\nspune ce să formateze (luna fmt src/ fisier.lua) sau folosește - pentru stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "niciun Luna.toml aici sau mai sus: fără căi, luna lint lucrează pe un proiect\nspune ce să verifice (luna lint src/ fisier.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "niciun Luna.toml aici sau deasupra: rulați `luna task` într-un proiect (luna init creează unul)",
  ["no benchmarks found"] = "niciun benchmark găsit",
  ["no build report"] = "fără raport",
  ["no free port from {port} to the 20 ports after it"] = "niciun port liber de la {port} la următoarele 20",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "niciun fișier de intrare și niciun Luna.toml aici sau mai sus: dă un fișier (luna build app.lua) sau creează un proiect (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "niciun script și niciun Luna.toml aici sau mai sus: dă un fișier (luna run --watch app.lua) sau creează un proiect (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "niciun script și niciun Luna.toml aici sau mai sus: dă un fișier (luna run app.lua) sau creează un proiect (luna init)",
  ["no such directory: {path}"] = "director absent: {path}",
  ["no such lint or group: {name}{hint}"] = "lint sau grup inexistent: {name}{hint}",
  ["no such source: {path}"] = "sursă absentă: {path}",
  ["no task named {name}"] = "nicio sarcină {name}",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "nicio sarcină: adăugați un tabel [tasks.<nume>] în Luna.toml",
  ["no tests found"] = "niciun test găsit",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require nestatic: modulul trebuie inclus cu un require literal, altfel va eșua la rulare",
  ["not empty: no colors (no-color.org)"] = "nevidă: fără culori (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "nimic nu e documentat ca {name}{hint}",
  ["nothing to run"] = "nimic de rulat",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] = "nicăieri pentru cache: setați LUNA_CACHE_DIR (sau HOME)",
  ["one function, in the terminal"] = "o funcție, în terminal",
  ["only musl is supported on linux"] = "pe linux e suportat doar musl",
  ["only gnu (mingw-w64) is supported on windows"] = "pe windows e suportat doar gnu (mingw-w64)",
  ["@std.{module} cannot be used on {system} yet: {reason}"] =
  "@std.{module} nu poate fi încă folosit pe {system}: {reason}",
  ["only some tests"] = "doar unele teste",
  ["operating system not supported yet"] = "sistem de operare încă nesuportat",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arhitectură sau triplet; repetabil; implicit: gazda",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binarul de ieșire (implicit: dist/<name> într-un proiect, altfel intrarea fără .lua în directorul curent); o singură țintă",
  ["package name (default: the directory's name)"] = "numele pachetului (implicit: al directorului)",
  ["path leaves the module: {path}"] = "calea iese din modul: {path}",
  ["pattern {pattern} matches {n} files"] = "tiparul {pattern} găsește {n} fișiere",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (implicit), short (o linie) sau json (un obiect)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "afișează un ghid pentru agenți IA: cum folosești luna și îi citești doc",
  ["print the tasks in the order they would run, and run none"] =
  "arată sarcinile în ordinea rulării, fără a rula vreuna",
  ["printed {got}, expected {expected}"] = "a afișat {got}, se aștepta {expected}",
  ["private"] = "privat",
  ["program"] = "program",
  ["required table"] = "tabel obligatoriu",
  ["restart it when a file it loaded (or Luna.toml) changes"] =
  "repornește când se schimbă un fișier încărcat sau Luna.toml",
  ["restarting: {what}"] = "repornire: {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "nu rescrie nimic: listează ce s-ar schimba, iese cu 1 dacă e cazul",
  ["rewrite the snapshots (test.snapshot) that differ"] = "rescrie snapshot-urile (test.snapshot) diferite",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "doar testele al căror nume complet (\"grup > test\") urmează tiparul Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "rulează benchmark-urile (*_bench.lua, bench_*.lua; @std.bench) în loc de teste, câte un fișier",
  ["run the examples and write the values the code gives after their -->"] =
  "rulează exemplele și scrie după --> valorile date de cod",
  ["run the examples of the docs (doctests); write nothing"] =
  "rulează exemplele documentației (doctests); nu scrie nimic",
  ["run the examples of the docs, as luna test does"] = "rulează exemplele documentației, ca luna test",
  ["runtime sources missing in {path}"] = "lipsesc sursele runtime-ului în {path}",
  ["script and luna cannot both be set"] = "script și luna nu pot fi puse împreună",
  ["searched in:"] = "căutat în:",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "servește documentația luna pe localhost: ghidurile ei și referința @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "servește site-ul pe localhost, refăcut și reîncărcat la fiecare schimbare",
  ["show each step and each compiler command"] = "arată fiecare pas și comandă de compilare",
  ["signal {signal}"] = "semnalul {signal}",
  ["since {version}"] = "din {version}",
  ["source"] = "sursă",
  ["src/, every warning an error (for CI)"] = "src/, orice avertisment e eroare (CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "pornit de editor, care îi vorbește prin stdin și stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "vorbește prin stdin și stdout (implicit; editoarele îl adaugă)",
  ["target not installed: {triple} (missing {path})"] = "țintă neinstalată: {triple} (lipsește {path})",
  ["task {name} failed: {how}"] = "sarcina {name} eșuat: {how}",
  ["task {name}: the script {path} does not exist"] = "sarcina {name}: scriptul {path} nu există",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "fișiere și directoare de test (implicit: paths din [test], sau .)",
  ["the background's color, when the terminal does not tell it"] = "culoarea fundalului, când terminalul nu o spune",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "baza cache-ului fără LUNA_CACHE_DIR (implicit: ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "numele directorului {name} nu e un nume de pachet valid ([a-z][a-z0-9_-]*, maxim 64 de caractere): folosiți --name <name>",
  ["the document changed while it was formatted"] = "documentul s-a schimbat în timpul formatării",
  ["the example should have raised an error, and it did not"] = "exemplul trebuia să arunce o eroare și nu a făcut-o",
  ["the file is read-only"] = "fișierul e doar citire",
  ["the files have no directory in common besides /"] = "fișierele nu au în comun decât directorul /",
  ["the modules of @std, in the terminal"] = "modulele @std, în terminal",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "ieșirea ar suprascrie intrarea ({path}); alegeți alta cu -o",
  ["the program's entry (default: the project's)"] = "intrarea programului (implicit: a proiectului)",
  ["the project's entry, restarted on changes"] = "intrarea proiectului, repornită la schimbări",
  ["a program on standard input, as luna -"] = "un program pe intrarea standard, ca luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "site-ul proiectului, în [doc] output (dist/doc)",
  ["the project, for two targets"] = "proiectul, pentru două ținte",
  ["the runtime"] = "runtime-ul",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "scriptul, sau - pentru un program pe intrarea standard (implicit: intrarea proiectului)",
  ["the script's arguments (in `arg` and `...`)"] = "argumentele scriptului (în `arg` și `...`)",
  ["the share of documented items, per module"] = "partea de elemente documentate, pe modul",
  ["the site has no page at {path}"] = "site-ul nu are pagină la {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "limba sistemului, dacă nu există LC_ALL sau LC_MESSAGES",
  ["the tasks to run (default: list them)"] = "sarcinile de rulat (implicit: le listează)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "tipul terminalului: *-256color dă 256 de culori, dumb deloc",
  ["the value is {got}, and the example expects {expected}"] = "valoarea este {got}, iar exemplul așteaptă {expected}",
  ["the whole project"] = "tot proiectul",
  ["the width of the help when it is not a terminal"] = "lățimea ajutorului când nu e un terminal",
  ["these files already exist, nothing was written:"] = "aceste fișiere există deja, nu s-a scris nimic:",
  ["timed out after {seconds} s"] = "timp expirat după {seconds} s",
  ["total"] = "total",
  ["truecolor or 24bit: 16 million colors"] = "truecolor sau 24bit: 16 milioane de culori",
  ["unknown @std module: {name}"] = "modul @std necunoscut: {name}",
  ["unknown architecture: {name}"] = "arhitectură necunoscută: {name}",
  ["unknown code {code}{hint}"] = "cod necunoscut {code}{hint}",
  ["unknown directive '{name}'"] = "directivă necunoscută '{name}'",
  ["unknown flag {flag}"] = "opțiune invalidă {flag}",
  ["unknown key"] = "cheie invalidă",
  ["unknown operating system: {name}"] = "sistem de operare necunoscut: {name}",
  ["unknown table"] = "tabel invalid",
  ["unsupported character in the path"] = "caracter nesuportat în cale",
  ["value"] = "valoare",
  ["warn for a lint, a code or a group"] = "avertizează pentru un lint, cod sau grup",
  ["watching {n} file"] = { one = "urmăresc {n} fișier", few = "urmăresc {n} fișiere", other = "urmăresc {n} fișiere" },
  ["what to optimize for (default: speed)"] = "ce să optimizeze (implicit: speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "dacă programul eșuează, nu întreba linterul despre eroare",
  ["where (default: the current directory; created if missing)"] =
  "unde (implicit: directorul curent; creat dacă lipsește)",
  ["where --format writes (a directory; - is stdout)"] = "unde scrie --format (un director; - e stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] = "unde luna build ține runtime-ul și obiectele @std",
  ["where the compiled runtime and @std objects are kept"] = "unde se păstrează runtime-ul compilat și obiectele @std",
  ["with --serve, the first port tried (default 4242)"] = "cu --serve, primul port încercat (implicit 4242)",
  ["with --watch, clear the screen before each run"] = "cu --watch, curăță ecranul înainte de fiecare rulare",
  ["with examples"] = "cu exemple",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "scrie tipurile ---@param și ---@return deduse de LuaLS (căile: fișiere sau directoare)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "scrie documentația cu site-ul deschis într-un browser: se reîncarcă la salvare",
  ["write the types LuaLS infers into src/"] = "scrie în src/ tipurile deduse de LuaLS",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} erori lint în program: corectează-le, sau --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} avertismente lint în program: `luna lint` le arată",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file}: o traducere fără originalul ei ({original} nu există)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file}: scris în limba site-ului ({language}); originalul este {original}",
  ["{key}: must be a URL (https://…)"] = "{key}: trebuie să fie URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key}: trebuie un întreg de la 1 la 10000",
  ["{key}: must be allow, warn or deny"] = "{key}: trebuie allow, warn sau deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key}: trebuie keep sau un număr de spații până la 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key}: trebuie keep, fixed(N), min(N) sau max(N), N până la 10000",
  ["{key}: must be one of {values}"] = "{key}: trebuie unul din {values}",
  ["{key}: must be true or false"] = "{key}: trebuie true sau false",
  ["{key}: no such lint or group"] = "{key}: lint sau grup inexistent",
  ["{name} is an internal luna module"] = "{name} e un modul intern luna",
  ["{name} is internal to @std.{owner}"] = "{name} e intern în @std.{owner}",
  ["{name} is not a task"] = "{name} nu e o sarcină",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} există doar în luna (luna run); nu poate intra într-un binar",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark(uri) în {files} fișier(e), {failed} eșuate ({seconds} s)",
  ["{n} file"] = { one = "{n} fișier", few = "{n} fișiere", other = "{n} fișiere" },
  ["{n} file changed"] = { one = "{n} fișier modif.", few = "{n} fișiere modif.", other = "{n} fișiere modif." },
  ["{n} module"] = { one = "{n} modul", few = "{n} module", other = "{n} de module" },
  ["{n} test file"] = { one = "{n} fiș. test", few = "{n} fiș. test", other = "{n} fiș. test" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} test(e) în {files} fișier(e): {passed} trecute, {failed} eșuate{others} ({seconds} s)",
  ["{path} changed"] = "{path} modif.",
  ["{path} changed while luna formatted it: left as it is"] = "{path} s-a schimbat cât luna îl formata: lăsat așa",
  ["{path} created"] = "{path} creat",
  ["{path} is already a project (it has a {file})"] = "{path} e deja un proiect (are un {file})",
  ["{path} is already inside the project at {project}"] = "{path} e deja în proiectul din {project}",
  ["{path} is not a file or a directory"] = "{path} nu e nici fișier, nici director",
  ["{path} is not luna's and says another style for: {keys}"] = "{path} nu e al luna și cere alt stil pentru: {keys}",
  ["{path} is not under {root}, the project of the first file"] = "{path} nu e în {root}, proiectul primului fișier",
  ["{path} leads out of the site's directory"] = "{path} iese din directorul site-ului",
  ["{path} removed"] = "{path} șters",
  ["{path}: does not parse: left as it is"] = "{path}: nu se citește: lăsat așa",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path}: formatat, nu s-ar compila sau ar face altceva: lăsat așa",
  ["{path}: formatting it again kept changing it: left as it is"] = "{path}: reformatarea îl tot schimba: lăsat așa",
  ["{path}: no such Lua file"] = "{path}: fișier Lua inexistent",
  ["{path}: not a directory"] = "{path}: nu e un director",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path}: nimic de documentat (un modul este ce întoarce fișierul său)",
  ["{tool} is run by the backend, before the command line"] = "{tool} e rulat de backend, înainte de linia de comandă",
  ["task {name} is already running: {path}"] = "sarcina {name} rulează deja: {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "argumentele de după -- cer o sarcină care rulează ceva, nu un grup",
  ["must be one line without control characters"] = "o singură linie, fără caractere de control",
  ["names and values cannot contain a NUL character"] = "numele și valorile nu pot conține un caracter NUL",
  ["a file path has no empty, . or .. part"] = "o cale nu are părți goale, . sau ..",
  ["a file path is relative, as data/table.txt"] = "o cale de fișier este relativă, ca data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "un nume de modul are identificatori cu puncte, ca tools.names",
  ["env needs a variable name, as env:HOME"] = "env cere un nume de variabilă, ca env:HOME",
  ["exit code {code}"] = "cod {code}",
  ["must be a string or false"] = "trebuie să fie un șir sau false",
  ["net takes no value"] = "net nu are valoare",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "nu e o permisiune: folosește net, run:<nume>, env:<NUME> sau read:<cale>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read cere o cale absolută, ca read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run cere un nume de program, ca run:docker",
  ["the build script {path} does not exist"] = "scriptul de build {path} nu există",
  ["the content of a file is a string"] = "conținutul unui fișier este un șir",
  ["the module {name} is generated twice"] = "modulul {name} este generat de două ori",
  ["the names luna and std are luna's"] = "numele luna și std sunt ale lui luna",
  ["the source of a module is a string"] = "sursa unui modul este un șir",
  ["{script} ended before it finished ({how})"] = "{script} s-a oprit înainte de final ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ cere un script de build care generează fișiere (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "tiparele din @build/ și din surse nu se amestecă într-un apel",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "modulul {name} e generat de build.lua și există și ca sursă: {path}",
  ["an environment variable's name is a string"] = "numele unei variabile de mediu este un șir",
  ["an input is the path of a file"] = "o intrare este calea unui fișier",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} nu este disponibil în build.lua, care rulează într-un sandbox",
  ["use build.env(name)"] = "cu build.env(nume)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua nu poate încărca bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "scrierea {path} nu e permisă: build.lua scrie doar în build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "lasă build.lua să descarce (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programe permise; fără valoare: toate",
  ["variables build.lua may read; bare: any"] = "variabile permise; fără valoare: toate",
  ["paths build.lua may read; bare: any"] = "căi permise; fără valoare: toate",
  ["give build.lua every permission"] = "dă build.lua toate permisiunile",
  ["never ask for a permission: refuse it"] = "nu cere permisiuni: le refuză",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} cere acces {kind} la \"{target}\".",
  ["{script} requests {kind} access."] = "{script} cere acces {kind}.",
  ["Requested by `{api}` at {where}."] = "Cerut de `{api}` la {where}.",
  ["Learn more at: luna --explain E1102"] = "Mai multe: luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Rulează din nou cu {flag} ca să nu mai întrebe.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "Permiți? [y/n/A] (y = da; n = nu, refuză; A = permite toate permisiunile {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Răspuns necunoscut: scrie y, n sau A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} cere acces {kind}{target} (E1102): dă {flag}, sau adaugă \"{entry}\" la allow în [build] din Luna.toml",
  [" to {target}"] = " la {target}",
  ["archiving {what} failed (see the error above)"] = "arhivarea {what} a eșuat (vezi eroarea de mai sus)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] = "build.cc cere un tabel, ca { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc: std este un nume, ca c11 sau c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable cere un tabel, ca { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "numele de modul {name} apare de două ori în build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "modulul nativ {name} din build.lua nu se încarcă aici (E1108): benchmark-urile și doctest-urile nu îl încarcă",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call}: objects e lista dată de build.cc sau build.archive",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call}: numele are litere, cifre, _ . + și -",
  ["{call}: {field} is a list of strings"] = "{call}: {field} e o listă de texte",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch cere un tabel, ca { url = \"https://…\", sha256 = \"<64 cifre hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch ia un URL http, https sau file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch: extract e true, sau { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install ia un fișier al proiectului sau unul făcut sau scris de script în build.out: {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run rulează luna, un program făcut de script, sau unul permis de run:<nume>",
  ["build.run takes its options as a table"] = "build.run ia opțiunile într-un tabel",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run: cwd e un director al proiectului sau din build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "instalat {files} în {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] =
  "fișierul de la {url} are hash-ul {got}, nu {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] = "proiectul nu are intrare Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "proiectul nu are intrare Lua ([build] entry = false) nici build script",
  ["{program} is not on PATH"] = "{program} nu e în PATH",
  ["@std.build exists only in build.lua"] = "@std.build există doar în build.lua",
  ["The program runs with your rights, outside the sandbox."] =
  "Programul rulează cu drepturile tale, în afara sandbox-ului.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call}: flagul {flag} nu este permis (E1103): ar putea citi sau scrie un fișier",
  ["{call}: a library is a name, as m or pthread (E1103)"] =
  "{call}: o bibliotecă este un nume, ca m sau pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call}: o cale este un șir fără octet NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call}: {path} este o legătură, iar build.lua nu scrie prin legături (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call}: un mod este un șir (E1103)",
  ["a name has no control characters"] =
  "un nume nu are caractere de control",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "copia editorului a ceea ce a făcut build.lua nu este scrisă: {path} este o legătură sau nu un director",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install nu scrie printr-o legătură: {path} este una (sau nu este un director)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "binarul nu se scrie printr-o legătură: {path} este una (sau nu este un director)",
  ["the module name {name} clashes with {other} in build.lua"] =
  "numele de modul {name} intră în conflict cu {other} în build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call}: o sursă este un fișier C sau C++ (.c, .cc, .cpp, .cxx), niciodată assembly sau un antet: {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call}: codul din {path} are {directive}, care citește un fișier sau creează alte directive (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH este un număr întreg de secunde între 0 și {max}, nu „{value}” (E1113)",
  ["a dependency name cannot be empty"] = "un nume de dependență nu poate fi gol",
  ["a table needs exactly one of version and commit"] = "un tabel cere exact una dintre version și commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit are 7-40 de cifre hexazecimale",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "trebuie să fie un tag de versiune precum v1.2.0 (sau un tabel cu commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: un nume git este <gazdă>/<proprietar>/<depozit>",
  ["{name}: leave out the .git suffix"] = "{name}: scoateți sufixul .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: calea trebuie să fie componente de litere, cifre, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: scrieți numele fără schemă (github.com/proprietar/depozit)",
  ["no version of {name} satisfies every requirement:"] = "nicio versiune a {name} nu satisface toate cerințele:",
  ["{from} wants {requirement}"] = "{from} cere {requirement}",
  ["none"] = "nimic",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} nu are versiune pentru {requirement} (disponibile: {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "cerințele dependențelor își schimbă mereu alegerea una alteia",
  ["{package} gives the module {module}, a name of @std"] = "{package} oferă modulul {module}, un nume din @std",
  ["the module {module} is given by {first} and by {second}"] = "modulul {module} este oferit de {first} și de {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] din Luna.toml nu poate fi editat: {why}",
  ["a git package needs a commit"] = "un pachet git cere un commit",
  ["invalid name"] = "nume invalid",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "este scris inline sau cu chei cu puncte; scrieți un tabel [dependencies]",
  ["line {n} has text after the value"] = "linia {n} are text după valoare",
  ["line {n} is not a key and a value"] = "linia {n} nu este o cheie și o valoare",
  ["line {n}: a value on one line was expected"] = "linia {n}: se aștepta o valoare pe un rând",
  ["modules must be an array of strings"] = "modules trebuie să fie un array de șiruri",
  ["package must be an array of tables"] = "package trebuie să fie un array de tabele",
  ["requires must be an array of strings"] = "requires trebuie să fie un array de șiruri",
  ["the package appears twice"] = "pachetul apare de două ori",
  ["the table appears twice"] = "tabelul apare de două ori",
  ["tree must be h1: and a base64 sha256"] = "tree: h1: și un sha256 în base64",
  ["version must be a string"] = "version trebuie să fie un șir",
  ["version {version} is not one luna knows (it knows {known})"] =
  "luna nu cunoaște versiunea {version} (cunoaște {known})",
  ["{file}: {problem}"] = "{file}: {problem}",
  ["{text}: expected <name> <requirement>"] = "{text}: se aștepta <nume> <cerință>",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "arborele din cache {dir} are hash {actual}, nu {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] = "{path}: un nume cu newline nu poate fi într-un arbore",
  ["{tree} is not in the cache"] = "{tree} nu este în cache",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} trebuie descărcat, iar --offline (sau LUNA_OFFLINE=1) interzice rețeaua",
  ["{url}: HTTP {status}"] = "{url}: HTTP {status}",
  ["{url}: only https is allowed"] = "{url}: este permis doar https",
  ["{url}: the archive cannot be extracted: {error}"] = "{url}: arhiva nu poate fi extrasă: {error}",
  ["{url}: too many redirects"] = "{url}: multe redirecționări",
  ["{url}: {error}"] = "{url}: {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "niciun commit {prefix}: cu un hash scurt se găsesc doar commit-urile spre care arată un tag sau o ramură; folosiți toate cele 40 de cifre",
  ["the commit {prefix} is ambiguous"] = "commit-ul {prefix} este ambiguu",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} nu este o gazdă de la care luna poate descărca arhive (GitHub, GitLab, Forgejo și Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} nu anunță HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} nu are commit-ul {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) nu este în cache, iar --offline (sau LUNA_OFFLINE=1) interzice rețeaua",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version}: fișierele servite de gazdă au hash {actual}, iar Luna.lock fixează {expected}",
  ["{name}: no such repository ({url})"] = "{name}: depozitul nu există ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url}: nu este un depozit git (răspunsul nu este protocolul HTTP inteligent git)",
  ["a git repository at a commit"] = "un depozit git la un commit",
  ["never use the network (an error for what must be fetched)"] =
  "nu folosește rețeaua (eroare dacă trebuie descărcat ceva)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "niciun Luna.toml aici sau deasupra: rulați `luna add` într-un proiect (luna init creează unul)",
  ["note:"] = "notă:",
  ["nothing to change"] = "nimic de schimbat",
  ["the latest tag of a git repository"] = "ultimul tag al unui depozit git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} nu are tag-uri semver: fixat la ramura implicită la {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} este deja o dependență (luna add {name}@latest o actualizează)",
  ["{name} is named twice"] = "{name} apare de două ori",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name}: arborele oferă alte module decât Luna.lock ({actual} în loc de {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ cere o versiune, un commit sau latest",
  ["{package} already gives the module {module}"] = "{package} oferă deja modulul {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} nu este nici tag de versiune, nici commit",
  ["not empty or 0: no network, only the cache"] = "nevid și nu 0: fără rețea, doar cache",
  ["Luna.lock is not in luna's form"] = "Luna.lock nu are forma lui luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "lui Luna.lock îi lipsește o dependență din Luna.toml: rulați luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Aliniază Luna.toml și Luna.lock la cod",
  ["add, remove and check what the code needs"] = "adaugă, elimină și verifică ce cere codul",
  ["and {n} more"] = "și încă {n}",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "nu schimbă nimic: listează ce s-ar schimba, iese cu 1 dacă ceva s-ar schimba",
  ["for CI: change nothing, fail if anything would change"] =
  "pentru CI: nu schimbă nimic, eșuează dacă ceva s-ar schimba",
  ["luna tidy would change {n} thing(s)"] = "luna tidy ar schimba {n} lucru(ri)",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "niciun Luna.toml aici sau deasupra: rulați `luna tidy` într-un proiect (luna init creează unul)",
  ["nothing requires it"] = "nimic nu o cere",
  ["required at {place}"] = "cerut în {place}",
  ["the module {module} is required but no dependency gives it"] =
  "modulul {module} este cerut dar nicio dependență nu îl oferă",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] = "{api} cere acces {kind}{target} (E1102): dați {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "oglinda dependențelor nu se scrie printr-un link: {path} este unul (sau nu este un director)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "alt luna (procesul {pid}) schimbă dependențele acestui proiect; am așteptat {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml nu e TOML valid",
  ["the result would not be valid TOML ({why})"] = "rezultatul nu ar fi TOML valid ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "rezultatul nu ar spune ce s-a vrut (un [dependencies] într-un șir pe mai multe linii?)",
  ["must not contain control characters, quotes or backslashes"] =
  "nu poate conține caractere de control, ghilimele sau backslash",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name}: versiunea, commit-ul sau cerința are un caracter ce nu poate fi scris în Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "dependențele cer mai mult de {max} pachete: luna nu le mai rezolvă",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dependențe par nefolosite și niciuna nu e ștearsă: codul cere module cu un nume pe care luna nu îl poate citi:",
  ["kept: {names}"] = "rămân: {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "build.lua din {package} generează modulul {module}, {why}",
  ["the project's build.lua"] = "build.lua al proiectului",
  ["a name that {who} has"] = "un nume din {who}",
  ["a name of @std, luna or Lua"] = "un nume din @std, luna sau Lua",
  ["which is not under a name the package owns ({names})"] = "care nu e sub un nume al pachetului ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS: {entry} nu este host=<bază http locală>",
  ["{first} and {second} both generate the file {path}"] = "{first} și {second} generează același fișier {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] = "nu se poate garanta oglinda dependențelor: {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "cache-ul este privat utilizatorului său: {path} este o legătură, aparține altcuiva sau oricine poate scrie în el; corectați proprietarul și modul, sau setați LUNA_CACHE_DIR la un director al dumneavoastră",
  ["commit must be 40 hexadecimal digits"] = "commit: 40 de cifre hex",
  ["line {n}: {name} is written twice"] = "linia {n}: {name} e scris de două ori",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "dependențele: <gazdă>/<cale>, cu @versiune, @commit sau @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} nu este <gazdă>/<cale>, numele unui depozit git",
  ["a git repository, in the 1.x series"] = "un depozit git, din seria 1.x",
  ["name its source: luna add <host>/<path>"] = "precizați sursa: luna add <gazdă>/<cale>",
  ["Add dependencies: git repositories"] = "Adaugă dependențe: depozite git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Pornește REPL-ul: Lua pe care îl scrieți, cu rezultatele",
  ["interrupted"] =
  "întrerupt",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "istoric nescris: intrările acestei sesiuni se pierd ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help pentru ajutor",
  ["search"] =
  "caută",
  ["no match"] =
  "niciunul",
  ["{usage} needs an argument"] =
  "{usage} cere un argument",
  ["{name} is not loaded"] =
  "{name} nu este încărcat",
  ["no module is loaded from the project"] =
  "niciun modul al proiectului nu e încărcat",
  ["reloaded: {names}"] =
  "reîncărcat: {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "modulele native din build.lua nu pot fi cerute în REPL ({names}): luna nu încarcă obiecte partajate",
  ["no welcome and no goodbye"] =
  "fără salut, fără rămas-bun",
  ["(error without a message)"] =
  "(eroare fără mesaj)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "oprește o intrare după atâtea secunde (implicit: fără limită)",
  ["July 20, 1969 A.D."] =
  "20 iulie 1969 d.Hr.",
  ["Here Men from the Planet Earth"] =
  "Aici oameni de pe planeta Pământ",
  ["First set Foot upon the Moon"] =
  "au pășit întâi pe Lună",
  ["We came in Peace for all Mankind"] =
  "Am venit în pace pentru întreaga omenire",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help pentru ajutor · Ctrl-D ieșire",
  ["{years} years ago today"] =
  "acum {years} de ani, azi",
  ["Mission complete. Safe travels, astronaut."] =
  "Misiune îndeplinită. Drum bun, astronaut.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, am avut o problemă. Drum bun, astronaut.",
  ["Keys"] =
  "Taste",
  ["move along the line"] =
  "mută pe linie",
  ["move by word"] =
  "pe cuvânt",
  ["cut a word, to the start, to the end"] =
  "taie un cuvânt, până la început, la sfârșit",
  ["paste what was cut"] =
  "lipește ce s-a tăiat",
  ["add a line"] =
  "linie nouă",
  ["complete"] =
  "completare",
  ["history that starts with what is typed"] =
  "istoric care începe cu ce s-a scris",
  ["search the history"] =
  "caută în istoric",
  ["clear the screen"] =
  "curăță ecranul",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "șterge intrarea, oprește ce rulează, sau iese pe o linie goală",
  ["quit on an empty line"] =
  "iese pe linie goală",
  ["Commands"] =
  "Comenzi",
  ["this help"] =
  "acest ajutor",
  ["the documentation of a name"] =
  "documentația unui nume",
  ["run a file in the session"] =
  "rulează un fișier în sesiune",
  ["forget a module, or every project module"] =
  "uită un modul, sau toate ale proiectului",
  ["a new session"] =
  "o sesiune nouă",
  ["quit"] =
  "iese",
  ["a host serves this project already"] =
  "un host servește deja acest proiect",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Adaugă biblioteci de partea luna la proiectul punții (luna add)",
  ["added [bridge] to {path}"] =
  "[bridge] adăugat în {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compilează un binar luna doar cu ce folosește puntea",
  ["built {path} ({count} @std modules)"] =
  "compilat {path} ({count} module @std)",
  ["kept {path} as is"] =
  "{path} intact",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "nu există Luna.toml aici sau mai sus: rulează întâi `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "reîncarcă modulele de partea luna când se schimbă și înregistrează fiecare apel",
  ["run in the background (the log is in the host's directory)"] =
  "rulează în fundal (jurnalul e în directorul host-ului)",
  ["Run luna beside an engine that embeds Lua"] =
  "Rulează luna lângă un motor care încorporează Lua",
  ["Run the host for the project in the current directory"] =
  "Rulează host-ul proiectului din directorul curent",
  ["the build for {target} failed"] =
  "compilarea pentru {target} a eșuat",
  ["the dependencies, as luna add takes them"] =
  "dependențele, așa cum le primește luna add",
  ["the engine's project (default: the current directory)"] =
  "proiectul motorului (implicit: directorul curent)",
  ["the host did not start: {message} (its log: {log})"] =
  "host-ul nu a pornit: {message} (jurnalul lui: {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "SDK-ul, [bridge] și bridge/ în game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "ținta, repetabilă (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Scrie SDK-ul în proiectul unui motor",
  ["wrote {path}"] =
  "scris {path}",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (implicit), grouped, dot, json, svg sau treemap (ce aduce fiecare modul)",
  ["for svg: down (default), right or radial"] = "pentru svg: down (implicit), right sau radial",
  ["for svg: box (default) or dot"] = "pentru svg: box (implicit) sau dot",
  ["write there (default: standard output)"] = "scrie acolo (implicit: ieșirea standard)",
  ["expand @std: its modules, internal parts and native cores"] =
  "extinde @std: modulele, părțile interne și nucleele native",
  ["the packages of Luna.lock, not the modules"] = "pachetele din Luna.lock, nu modulele",
  ["what each module adds to a binary, and what removing it saves"] =
  "ce adaugă fiecare modul unui binar și ce economisește eliminarea lui",
  ["for --sizes: os/arch (default: the host)"] = "pentru --sizes: os/arch (implicit: gazda)",
  ["for --sizes: what to optimize for (default: speed)"] = "pentru --sizes: ce se optimizează (implicit: speed)",
  ["only what a module depends on and what uses it"] = "doar de ce depinde un modul și ce îl folosește",
  ["cut the tree at N levels"] = "taie arborele la N niveluri",
  ["the project's modules as a tree"] = "modulele proiectului ca arbore",
  ["a picture of the modules"] = "o imagine a modulelor",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "Graful vine din require-urile literale găsite de luna build în bytecode; nu se execută nimic.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} nu este în graful acestui program (părțile din @std apar cu --std)",
  ["--layout and --style are for --format svg"] = "--layout și --style sunt pentru --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps arată pachetele: fără fișier, --sizes, --focus, --std sau --depth",
  ["--deps is shown as tree, dot or json"] = "--deps se arată ca tree, dot sau json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} scrie o imagine: folosiți -o <fișier> sau redirecționați ieșirea",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps are nevoie de un proiect: nu există Luna.toml aici sau mai sus",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "niciun fișier de intrare și niciun Luna.toml aici sau mai sus: dați un fișier (luna graph app.lua) sau creați un proiect (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "acest proiect nu are intrare Lua ([build] entry = false): dați un fișier (luna graph src/app.lua)",
  ["no dependencies"] = "fără dependențe",
  ["modules"] = "module",
  ["cycles"] = "cicluri",
  ["runtime (the Lua VM): {size}"] = "runtime (VM-ul Lua): {size}",
  ["modules: {size}"] = "module: {size}",
  ["depends on"] = "depinde de",
  ["nothing"] = "nimic",
  ["project"] = "proiect",
  ["packages"] = "pachete",
  ["what each module adds to a binary"] = "ce adaugă fiecare modul unui binar",
  ["line {n}"] = "linia {n}",
  ["As a tree"] = "Ca arbore",
  ["write failed: {error}"] = "scriere eșuată: {error}",
  ["own size"] = "mărime",
  ["if removed"] = "la scoatere",
  ["The module graph"] = "Graful modulelor",
  ["non-literal requires"] = "require-uri neliterale",
  ["what each module, @std's too, adds to a binary"] = "ce adaugă fiecare modul, și @std, binarului",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Arată cum se îmbină modulele: arbore, imagine, DOT, JSON",
  ["used by"] = "apelat de",
  ["built {name} in {seconds} s"] = "gata {name} în {seconds} s",
  ["built {made}"] = "gata {made}",
  ["in {into}"] = "în {into}",
  ["{n} target"] = { one = "{n} țintă", few = "{n} ținte", other = "{n} de ținte" },
  ["{n} object"] = { one = "{n} obiect", few = "{n} obiecte", other = "{n} obiecte" },
  ["build.summary takes a table with at least made = \"…\""] =
  "build.summary primește un tabel cu cel puțin made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary: message numește {name}, care nu e un câmp",
  ["resolve"] = "rezolvă",
  ["compile"] = "compilare",
  ["link"] = "legare",
  ["compile runtime"] = "compilare runtime",
  ["compile {module} ◆"] = "compilare {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary: {field} nu poate fi gol",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary: {field} trebuie să fie un număr întreg (0 sau mai mult)",
  ["build.summary: {field} must be text"] = "build.summary: {field} trebuie să fie text",
  ["build.summary: {field} is not a field"] = "build.summary: {field} nu este un câmp",
  ["build.summary is called once"] = "build.summary: un singur apel",
  ["generated"] = "generat",
  ["not fetched"] = "neobținut",
  ["some dependencies are not fetched: luna tidy fetches them"] =
  "unele dependențe nu sunt descărcate: luna tidy le descarcă",
  ["not in Luna.lock"] = "nu e în Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} este un modul al programului: -o ți-ar suprascrie codul",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t și -O sunt pentru --sizes (și --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml are [dependencies] dar nu există Luna.lock: rulează luna tidy pentru a le rezolva și fixa",
  ["a module name may only hold letters, digits, _, . and -"] = "un nume de modul admite doar litere, cifre, _, . și -",
}
