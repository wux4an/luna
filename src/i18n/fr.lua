-- luna in French: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- lit un programme sur l'entrée standard, et c'est un terminal : envoyez-lui un programme par un tube, ou lancez luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e demande le code à exécuter : luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "exécute du code Lua de la ligne de commande (`luna -` le lit sur stdin) : luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (peut-être {name} ?)",
  ["(an empty git repository)"] = "(un dépôt git vide)",
  [", {n} skipped"] = ", {n} ignorés",
  [", {n} todo"] = ", {n} à f.",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check et --fix demandent un projet (un Luna.toml ici ou au-dessus)",
  ["--clear needs --watch"] = "--clear exige --watch",
  ["--watch cannot watch standard input"] = "--watch ne suit pas l'entrée standard",
  ["--port needs --serve"] = "--port demande --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o veut une seule cible ({n} données) : avec plusieurs, chaque binaire est <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 fichiers à la fois, 10 s chacun",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Un runtime Lua 5.1 et ses outils dans un seul binaire statique.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Un nom est celui du projet, puis de @std ; il faut un projet. Fichiers et @std marchent partout. Voir internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Demandez-en un : `luna doc <nom>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Demandez-en un : `luna doc @std.fs.read`. Toute la documentation de luna, en site : `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilateur C (pilote Clang complet)",
  ["C++ compiler"] = "Compilateur C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Vérifie le code Lua : bogues et style (comme Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compile un programme Lua, ou le projet, en exécutables statiques",
  ["Contents"] = "Sommaire",
  ["Contents of this page"] = "Sur cette page",
  ["Copy and transform object files"] = "Copie et transforme des fichiers objets",
  ["Create a project (Luna.toml, src/, tests/)"] = "Crée un projet (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Crée et modifie des bibliothèques statiques",
  ["Deprecated"] = "Obsolète",
  ["Description"] = "Description",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "Les diagnostics sont ceux de luna lint (codes, niveaux, [lint] de Luna.toml) et le formatage celui de luna fmt. Voir docs/start/editors.md pour chaque éditeur.",
  ["Display the structure of an ELF file"] = "Affiche la structure d'un fichier ELF",
  ["Make Windows import libraries"] = "Crée des bibliothèques d'import",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documente le projet depuis son Lua annoté (ou montre un nom)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Outils intégrés (mêmes arguments que leurs équivalents LLVM/binutils)",
  ["Errors"] = "Erreurs",
  ["Every documented name"] = "Tous les noms documentés",
  ["Existing files are never overwritten."] = "Les fichiers existants ne sont jamais écrasés.",
  ["Extends {types}"] = "Étend {types}",
  ["Fields"] = "Champs",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] = "Formate le code Lua au style de luna ([fmt] de Luna.toml)",
  ["Found in the code"] = "Dans le code",
  ["Functions"] = "Fonctions",
  ["Generate the index of a static library"] = "Génère l'index d'une bibliothèque statique",
  ["Guides"] = "Guides",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "Dans un dossier, il cherche test_*.lua et *_test.lua, récursivement, sans entrer dans les dossiers cachés ; un fichier donné explicitement tourne même s'il ne correspond pas. Chaque fichier a son processus, comme `luna run`.",
  ["Index"] = "Index",
  ["Language"] = "Langue",
  ["List the symbols of an object file"] = "Liste les symboles d'un fichier objet",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS n'a pas fini en {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS a échoué (code {code}) : {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS n'est pas installé dans {path} (compilez luna avec xmake)",
  ["LuaLS's report cannot be read: {message}"] = "rapport de LuaLS illisible : {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, un fichier par module, dans [doc] output",
  ["Mentioned in:"] = "Mentionné dans :",
  ["Menu"] = "Menu",
  ["Metamethods"] = "Métaméthodes",
  ["Methods"] = "Méthodes",
  ["Modules"] = "Modules",
  ["Nothing matches the search."] = "Rien ne correspond à la recherche.",
  ["Nothing to document here yet."] = "Rien à documenter ici pour l'instant.",
  ["Operators"] = "Opérateurs",
  ["Other"] = "Autres",
  ["Parameter"] = "Paramètre",
  ["Parameters"] = "Paramètres",
  ["Programs"] = "Programmes",
  ["Re-exports"] = "Réexportés",
  ["Remove symbols and debug information"] = "Retire les symboles et le débogage",
  ["Returns"] = "Renvoie",
  ["Returns nil, a message and a code."] = "Renvoie nil, un message et un code.",
  ["Returns nil, a message and a code: {codes}."] = "Renvoie nil, un message et un code : {codes}.",
  ["Run a Lua script, or the project's entry"] = "Lance un script Lua, ou l'entrée du projet",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Lance les tâches du projet ([tasks] de Luna.toml)",
  ["Run the tests (@std.test)"] = "Lance les tests (@std.test)",
  ["Search"] = "Chercher",
  ["Search names, text or signatures (string -> integer)"] = "Cherchez noms, texte ou signatures (string -> integer)",
  ["Search the documentation"] = "Chercher dans la documentation",
  ["See also: {names}"] = "Voir aussi : {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Pour les éditeurs : LuaLS avec les lints et le style de luna",
  ["Show the version (also -V, --version)"] = "Affiche la version (aussi -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "affiche tous les champs du build : commit, Lua, LLVM, cible",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Taisez un endroit par un commentaire : ---@diagnostic disable-next-line: <name>. Les niveaux du projet : [lint.levels] de Luna.toml.",
  ["Site"] = "Site",
  ["Skip to the content"] = "Aller au contenu",
  ["Switch to the dark theme"] = "Passer au thème sombre",
  ["Switch to the light theme"] = "Passer au thème clair",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "Les outils intégrés répondent aussi à leur propre nom : avec un lien `cc -> luna`, `cc hello.c` équivaut à `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "La recherche a besoin de JavaScript ; l'index liste tous les noms.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "Le style est celui de luna (2 espaces, 120 colonnes, guillemets doubles) avec [fmt] de Luna.toml par-dessus : toute option du formateur, par nom. Voir internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Cette page n'est pas encore traduite.",
  ["Type"] = "Type",
  ["Types"] = "Types",
  ["Values"] = "Valeurs",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Sans fichier d'entrée, compile le projet (le Luna.toml le plus proche au-dessus) : entrée, dossier de sortie, optimisation et cibles viennent de sa section [build], et les options les remplacent.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}) : `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` est dans les Topics de {module}, qui n'a pas cet élément",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` est privé : la doc d'un élément public y renvoie, et il n'a pas de page",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` ne nomme rien que la doc du projet ou de @std connaisse",
  ["a file, in the terminal (in a project or not)"] = "un fichier, dans le terminal (dans un projet ou non)",
  ["a message has a bad Content-Length: {value}"] = "un message a un Content-Length invalide : {value}",
  ["a message has no Content-Length header"] = "un message n'a pas d'en-tête Content-Length",
  ["a message's header is too long"] = "l'en-tête d'un message est trop long",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "un nom (greet.hello, User:greeting, @std.fs.read), @std (ses modules) ou des fichiers Lua",
  ["a name of @std"] = "un nom de @std",
  ["a project in ./hello"] = "un projet dans ./hello",
  ["a script and its arguments"] = "un script et ses arguments",
  ["a small binary of app.lua"] = "un petit binaire de app.lua",
  ["a task, after its depends"] = "une tâche, après ses depends",
  ["a task, with arguments for it"] = "une tâche, avec ses arguments",
  ["alias"] = "alias",
  ["allow (silence) a lint, a code or a group"] = "autorise (tait) un lint, un code ou un groupe",
  ["also what is private (_name, ---@private, ---@package)"] = "aussi ce qui est privé (_nom, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] = "applique les correctifs sûrs, puis signale le reste",
  ["arguments after -- need exactly one task name"] = "les arguments après -- exigent un seul nom de tâche",
  ["cannot read {path}"] = "illisible : {path}",
  ["class"] = "classe",
  ["code {code}"] = "code {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "couleurs même sans terminal (0-3 : aucune, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] =
  "échec de la compilation de {what} : {file} (voir l'erreur)",
  ["copy as Markdown"] = "copier en Markdown",
  ["copy the link"] = "copier le lien",
  ["created project {name} in the current directory"] = "projet {name} créé dans le dossier courant",
  ["created project {name} in {path}"] = "projet {name} créé dans {path}",
  ["dependency cycle: {path}"] = "cycle de depends: {path}",
  ["do not ask the linter about the failures"] = "ne pas consulter le linter sur les échecs",
  ["do not create a git repository"] = "ne pas créer de dépôt git",
  ["do not lint the program before compiling it"] = "ne pas vérifier le programme avant de compiler",
  ["docs from {type}"] = "docs de {type}",
  ["documented"] = "documenté",
  ["does not exist: {path}"] = "n'existe pas : {path}",
  ["embedded: {files}, {size}"] = "intégrés : {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "terminé avec le code {code}",
  ["exited with {how}"] = "terminé avec {how}",
  ["exited without reporting ({how})"] = "terminé sans rapport ({how})",
  ["expected an error ({text}), but there was none"] = "une erreur ({text}) était attendue, aucune",
  ["expected an error with {text}, got {got}"] = "erreur attendue avec {text}, reçu {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] = "explique un code d'erreur, d'avis, de lint (E0101, L2050)",
  ["failures:"] = "échecs :",
  ["field"] = "champ",
  ["files and directories (default: the project)"] = "fichiers et dossiers (défaut : le projet)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "fichiers et dossiers (défaut : le projet) ; - formate stdin vers stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] =
  "fichiers en parallèle (défaut : jobs de [test], ou cœurs)",
  ["fix what can be fixed safely"] = "corrige ce qui est sûr",
  ["for CI: exit 1 when a file is not formatted"] = "pour la CI : sort avec 1 si un fichier est non formaté",
  ["found by the linter: {code} {name}: {message}"] = "trouvé par le linter : {code} {name} : {message}",
  ["from {type}"] = "de {type}",
  ["function"] = "fonction",
  ["guide"] = "guide",
  ["has nothing to run: set script, luna or depends"] = "n'exécute rien : indiquez script, luna ou depends",
  ["how much of the public API has docs and examples, per module"] =
  "la part de l'API publique documentée et avec exemples, par module",
  ["invalid define '{define}'"] = "define invalide '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nom de paquet invalide {name} : il doit suivre [a-z][a-z0-9_-]* (64 caractères au plus)",
  ["invalid pattern {pattern}"] = "motif invalide {pattern}",
  ["invalid target: {target}"] = "cible invalide : {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "son format de bytecode Lua ({bits} bits, {endian}-endian) diffère de l'hôte ; cible pas encore prise en charge",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "continuer : après le premier passage, relance les fichiers de test qui chargent un fichier modifié (et les nouveaux)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "tue un fichier après ce nombre de secondes, 0 = jamais (défaut : timeout de [test], ou 60)",
  ["killed by signal {signal}"] = "tué par le signal {signal}",
  ["link failed (see the error above)"] = "échec du lien (voir l'erreur plus haut)",
  ["linking {what} failed (see the error above)"] = "échec du lien de {what} (voir l'erreur plus haut)",
  ["list every lint: code, name, group, default level"] = "liste chaque lint : code, nom, groupe, niveau",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std répond dans le terminal et n'écrit aucun site ; pour la documentation de luna en site, lancez luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc a besoin d'un projet ici (un Luna.toml ici ou au-dessus) ; fichiers et @std marchent partout",
  ["luna doc serves localhost only"] = "luna doc ne sert que localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc prend des fichiers Lua, ou un nom ; pas les deux, ni plusieurs noms",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc : site servi sur http://localhost:{port}/ (Ctrl-C l'arrête)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc : {count} annotation(s) écrite(s) dans {files} fichier(s) ; {left} restante(s) (sans type inféré)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc : {count} valeur(s) d'exemple réécrite(s)",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc : {count} fichier(s) dans {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc : {count} page(s) dans {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt changerait ce fichier à partir de cette ligne",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt : {changed} sur {total} fichier(s) formaté(s)",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt : {changed} sur {total} fichier(s) changerai(en)t",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint : {count} correctif(s) dans {files} fichier(s)",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint : {errors} erreur(s), {warnings} avert. dans {files} fichier(s)",
  ["luna lsp: LuaLS stopped; restart the language server"] =
  "luna lsp : LuaLS s'est arrêté ; relancez le serveur de langage",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp : Luna.toml : {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "la documentation de luna manque dans {dir} ; lancez xmake pour la bâtir",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "langue de luna : en, es, pt, fr, it, ro, ca (défaut : LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna : corriger {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna : la visite de la documentation de luna est sur http://localhost:{port}/ (Ctrl-C l'arrête)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "fait d'un lint, code ou groupe une erreur (-D warnings : tous)",
  ["md (one file per module and type) or json (the model)"] = "md (un fichier par module et type) ou json (le modèle)",
  ["method"] = "méthode",
  ["module"] = "module",
  ["module not found: {name}"] = "module introuvable : {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "doit être MAJOR.MINOR.PATCH (ex. 0.1.0)",
  ["must be a colour as #rrggbb"] = "doit être une couleur #rrggbb",
  ["must be a non-empty array of strings"] = "doit être une liste de textes non vide",
  ["must be a relative path inside the project, without . or .. components"] =
  "doit être un chemin relatif dans le projet, sans composants . ou ..",
  ["must be a string"] = "doit être un texte",
  ["must be a table"] = "doit être une table",
  ["must be a table of strings"] = "doit être une table de textes",
  ["must be a whole number of seconds, 0 or more"] = "doit être un nombre entier de secondes, 0 ou plus",
  ["must be a whole number, 0 or more"] = "doit être un nombre entier, 0 ou plus",
  ["must be an array of strings"] = "doit être un tableau de textes",
  ["must be luna or system"] = "doit être luna ou system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "doit être en, es, pt, fr, it, ro ou ca",
  ["must be speed, size or debug"] = "doit être speed, size ou debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] =
  "doit suivre [a-z0-9][a-z0-9_:-]* (64 caractères au plus)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "doit suivre [a-z][a-z0-9_-]* (64 caractères au plus)",
  ["native module not installed: @std.{name} (missing {path})"] =
  "module natif non installé : @std.{name} (manque {path})",
  ["next steps:"] = "ensuite :",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "pas de Luna.toml ici ni au-dessus : sans chemins, luna fmt travaille sur un projet\nindiquez quoi formater (luna fmt src/ fichier.lua) ou - pour stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "pas de Luna.toml ici ni au-dessus : sans chemins, luna lint travaille sur un projet\nindiquez quoi vérifier (luna lint src/ fichier.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "pas de Luna.toml ici ni au-dessus : lancez `luna task` dans un projet (luna init en crée un)",
  ["no benchmarks found"] = "aucun benchmark trouvé",
  ["no build report"] = "pas de rapport",
  ["no free port from {port} to the 20 ports after it"] = "aucun port libre de {port} aux 20 suivants",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "ni fichier d'entrée ni Luna.toml ici ou au-dessus : donnez un fichier (luna build app.lua) ou créez un projet (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "ni script ni Luna.toml ici ou au-dessus : donnez un fichier (luna run --watch app.lua) ou créez un projet (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "ni script ni Luna.toml ici ou au-dessus : donnez un fichier (luna run app.lua) ou créez un projet (luna init)",
  ["no such directory: {path}"] = "dossier absent : {path}",
  ["no such lint or group: {name}{hint}"] = "lint ou groupe inconnu : {name}{hint}",
  ["no such source: {path}"] = "source absente : {path}",
  ["no task named {name}"] = "aucune tâche {name}",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "aucune tâche : ajoutez une table [tasks.<nom>] à Luna.toml",
  ["no tests found"] = "aucun test trouvé",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require non statique : le module doit être inclus par un require littéral, sinon il échouera",
  ["not empty: no colors (no-color.org)"] = "non vide : pas de couleurs (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "rien n'est documenté sous {name}{hint}",
  ["nothing to run"] = "rien à lancer",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] =
  "aucun endroit pour le cache : définissez LUNA_CACHE_DIR (ou HOME)",
  ["one function, in the terminal"] = "une fonction, dans le terminal",
  ["only musl is supported on linux"] = "seul musl est pris en charge sous linux",
  ["only gnu (mingw-w64) is supported on windows"] = "seul gnu (mingw-w64) est pris en charge sous windows",
  ["@std.{module} cannot be used on {system} yet: {reason}"] = "@std.{module} indisponible sous {system} : {reason}",
  ["only some tests"] = "certains tests",
  ["operating system not supported yet"] = "système pas encore pris en charge",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), architecture ou triplet ; répétable ; défaut : l'hôte",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binaire de sortie (défaut : dist/<name> dans un projet, sinon l'entrée sans .lua dans le dossier courant) ; une seule cible",
  ["package name (default: the directory's name)"] = "nom du paquet (défaut : celui du dossier)",
  ["path leaves the module: {path}"] = "le chemin sort du module : {path}",
  ["pattern {pattern} matches {n} files"] = "le motif {pattern} trouve {n} fichiers",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (défaut), short (une ligne) ou json (un objet)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "affiche un guide pour agents IA : utiliser luna et lire sa doc",
  ["print the tasks in the order they would run, and run none"] =
  "affiche les tâches dans l'ordre où elles tourneraient, sans en lancer",
  ["printed {got}, expected {expected}"] = "a affiché {got}, attendu {expected}",
  ["private"] = "privé",
  ["program"] = "programme",
  ["required table"] = "table requise",
  ["restart it when a file it loaded (or Luna.toml) changes"] =
  "le relance quand un fichier chargé (ou Luna.toml) change",
  ["restarting: {what}"] = "relance : {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "ne réécrit rien : liste ce qui changerait, sort avec 1 si besoin",
  ["rewrite the snapshots (test.snapshot) that differ"] = "réécrit les snapshots (test.snapshot) différents",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "seulement les tests dont le nom complet (\"groupe > test\") suit le motif Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "lance les benchmarks (*_bench.lua, bench_*.lua ; @std.bench) au lieu des tests, un fichier à la fois",
  ["run the examples and write the values the code gives after their -->"] =
  "exécute les exemples et écrit après leur --> les valeurs du code",
  ["run the examples of the docs (doctests); write nothing"] = "exécute les exemples de la doc (doctests) ; n'écrit rien",
  ["run the examples of the docs, as luna test does"] = "exécute les exemples de la doc, comme luna test",
  ["runtime sources missing in {path}"] = "sources du runtime absentes dans {path}",
  ["script and luna cannot both be set"] = "script et luna ne vont pas ensemble",
  ["searched in:"] = "cherché dans :",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "sert la documentation de luna sur localhost : ses guides et la référence de @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "sert le site sur localhost, reconstruit et rechargé à chaque changement",
  ["show each step and each compiler command"] = "montre chaque étape et chaque commande",
  ["signal {signal}"] = "signal {signal}",
  ["since {version}"] = "depuis {version}",
  ["source"] = "source",
  ["src/, every warning an error (for CI)"] = "src/, tout avert. en erreur (pour la CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "lancé par l'éditeur, qui lui parle par stdin et stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "parler par stdin et stdout (par défaut ; les éditeurs l'ajoutent)",
  ["target not installed: {triple} (missing {path})"] = "cible non installée : {triple} (manque {path})",
  ["task {name} failed: {how}"] = "tâche {name} échouée: {how}",
  ["task {name}: the script {path} does not exist"] = "tâche {name} : le script {path} n'existe pas",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "fichiers et dossiers de test (défaut : paths de [test], ou .)",
  ["the background's color, when the terminal does not tell it"] = "la couleur du fond, si le terminal ne la donne pas",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "la base du cache sans LUNA_CACHE_DIR (défaut : ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "le nom du dossier {name} n'est pas un nom de paquet valide ([a-z][a-z0-9_-]*, 64 caractères au plus) : utilisez --name <name>",
  ["the document changed while it was formatted"] = "le document a changé pendant le formatage",
  ["the example should have raised an error, and it did not"] = "l'exemple devait lever une erreur, et non",
  ["the file is read-only"] = "fichier en lecture seule",
  ["the files have no directory in common besides /"] = "les fichiers n'ont en commun que le répertoire /",
  ["the modules of @std, in the terminal"] = "les modules de @std, dans le terminal",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "la sortie écraserait l'entrée ({path}) ; choisissez-en une autre avec -o",
  ["the program's entry (default: the project's)"] = "l'entrée du programme (défaut : celle du projet)",
  ["the project's entry, restarted on changes"] = "l'entrée du projet, relancée aux changements",
  ["a program on standard input, as luna -"] = "un programme sur l'entrée standard, comme luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "le site du projet, dans [doc] output (dist/doc)",
  ["the project, for two targets"] = "le projet, pour deux cibles",
  ["the runtime"] = "le runtime",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "le script, ou - pour un programme sur l'entrée standard (défaut : l'entrée du projet)",
  ["the script's arguments (in `arg` and `...`)"] = "les arguments du script (dans `arg` et `...`)",
  ["the share of documented items, per module"] = "la part d'éléments documentés, par module",
  ["the site has no page at {path}"] = "le site n'a pas de page à {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "la langue du système, sauf si LC_ALL ou LC_MESSAGES existent",
  ["the tasks to run (default: list them)"] = "les tâches à lancer (par défaut : les lister)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "type de terminal : *-256color donne 256 couleurs, dumb aucune",
  ["the value is {got}, and the example expects {expected}"] = "la valeur est {got}, et l'exemple attend {expected}",
  ["the whole project"] = "tout le projet",
  ["the width of the help when it is not a terminal"] = "la largeur de l'aide hors d'un terminal",
  ["these files already exist, nothing was written:"] = "ces fichiers existent déjà, rien n'a été écrit :",
  ["timed out after {seconds} s"] = "délai dépassé après {seconds} s",
  ["total"] = "total",
  ["truecolor or 24bit: 16 million colors"] = "truecolor ou 24bit : 16 millions de couleurs",
  ["unknown @std module: {name}"] = "module @std inconnu : {name}",
  ["unknown architecture: {name}"] = "architecture inconnue : {name}",
  ["unknown code {code}{hint}"] = "code inconnu {code}{hint}",
  ["unknown directive '{name}'"] = "directive inconnue '{name}'",
  ["unknown flag {flag}"] = "option inconnue {flag}",
  ["unknown key"] = "clé inconnue",
  ["unknown operating system: {name}"] = "système inconnu : {name}",
  ["unknown table"] = "table inconnue",
  ["unsupported character in the path"] = "caractère non pris en charge",
  ["value"] = "valeur",
  ["warn for a lint, a code or a group"] = "avertit pour un lint, un code ou un groupe",
  ["watching {n} file"] = { one = "surveille {n} fichier", other = "surveille {n} fichiers" },
  ["what to optimize for (default: speed)"] = "quoi optimiser (défaut : speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "si le programme échoue, ne pas consulter le linter",
  ["where (default: the current directory; created if missing)"] = "où (défaut : le dossier courant ; créé s'il manque)",
  ["where --format writes (a directory; - is stdout)"] = "où --format écrit (un répertoire ; - est stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] =
  "où luna build garde le runtime compilé et les objets @std",
  ["where the compiled runtime and @std objects are kept"] = "où sont gardés le runtime compilé et les objets @std",
  ["with --serve, the first port tried (default 4242)"] = "avec --serve, le premier port essayé (défaut 4242)",
  ["with --watch, clear the screen before each run"] = "avec --watch, efface l'écran avant chaque lancement",
  ["with examples"] = "avec exemples",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "écrit les types ---@param et ---@return que LuaLS infère (les chemins : fichiers ou répertoires)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "écrivez la doc, le site ouvert dans un navigateur : rechargé à chaque sauvegarde",
  ["write the types LuaLS infers into src/"] = "écrit dans src/ les types que LuaLS infère",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} erreur(s) de lint : corrigez-les, ou utilisez --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} avert. de lint dans le programme : `luna lint` les montre",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file} : une traduction sans son original ({original} n'existe pas)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file} : écrit dans la langue du site ({language}) ; l'original est {original}",
  ["{key}: must be a URL (https://…)"] = "{key} : doit être une URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key} : doit être un entier de 1 à 10000",
  ["{key}: must be allow, warn or deny"] = "{key} : doit être allow, warn ou deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key} : doit être keep ou un nombre d'espaces jusqu'à 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key} : doit être keep, fixed(N), min(N) ou max(N), N ≤ 10000",
  ["{key}: must be one of {values}"] = "{key} : doit être l'un de {values}",
  ["{key}: must be true or false"] = "{key} : doit être true ou false",
  ["{key}: no such lint or group"] = "{key} : lint ou groupe inconnu",
  ["{name} is an internal luna module"] = "{name} est un module interne de luna",
  ["{name} is internal to @std.{owner}"] = "{name} est interne à @std.{owner}",
  ["{name} is not a task"] = "{name}, pas une tâche",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} n'existe que dans luna (luna run) ; il ne peut pas aller dans un binaire",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark(s) dans {files} fichier(s), {failed} en échec ({seconds} s)",
  ["{n} file"] = { one = "{n} fich.", other = "{n} fich." },
  ["{n} file changed"] = { one = "{n} fichier a changé", other = "{n} fichiers changés" },
  ["{n} module"] = { one = "{n} module", other = "{n} modules" },
  ["{n} test file"] = { one = "{n} fich. test", other = "{n} fich. test" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} test(s) dans {files} fichier(s) : {passed} ok, {failed} en échec{others} ({seconds} s)",
  ["{path} changed"] = "{path} a changé",
  ["{path} changed while luna formatted it: left as it is"] =
  "{path} a changé pendant que luna le formatait : laissé tel quel",
  ["{path} created"] = "{path} créé",
  ["{path} is already a project (it has a {file})"] = "{path} est déjà un projet (il a un {file})",
  ["{path} is already inside the project at {project}"] = "{path} est déjà dans le projet {project}",
  ["{path} is not a file or a directory"] = "{path} n'est ni un fichier ni un répertoire",
  ["{path} is not luna's and says another style for: {keys}"] =
  "{path} n'est pas de luna et dit un autre style pour : {keys}",
  ["{path} is not under {root}, the project of the first file"] =
  "{path} n'est pas dans {root}, le projet du premier fichier",
  ["{path} leads out of the site's directory"] = "{path} sort du dossier du site",
  ["{path} removed"] = "{path} supprimé",
  ["{path}: does not parse: left as it is"] = "{path} : illisible : laissé tel quel",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path} : formaté, il ne compilerait pas ou ferait autre chose : laissé tel quel",
  ["{path}: formatting it again kept changing it: left as it is"] =
  "{path} : le reformater le changeait encore : laissé tel quel",
  ["{path}: no such Lua file"] = "{path} : fichier Lua absent",
  ["{path}: not a directory"] = "{path} : pas un dossier",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path} : rien à documenter (un module est ce que son fichier renvoie)",
  ["{tool} is run by the backend, before the command line"] =
  "{tool} est lancé par le backend, avant la ligne de commande",
  ["task {name} is already running: {path}"] = "la tâche {name} est déjà en cours : {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "les arguments après -- exigent une tâche qui exécute, pas un groupe",
  ["must be one line without control characters"] = "doit tenir sur une ligne, sans caractères de contrôle",
  ["names and values cannot contain a NUL character"] = "noms et valeurs ne peuvent contenir un caractère NUL",
  ["a file path has no empty, . or .. part"] = "un chemin n'a pas de partie vide, . ni ..",
  ["a file path is relative, as data/table.txt"] = "un chemin est relatif, comme data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "un nom de module : identifiants à points, tools.names",
  ["env needs a variable name, as env:HOME"] = "env demande un nom de variable, comme env:HOME",
  ["exit code {code}"] = "code {code}",
  ["must be a string or false"] = "doit être une chaîne ou false",
  ["net takes no value"] = "net n'a pas de valeur",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "pas une permission : net, run:<nom>, env:<NOM> ou read:<chemin>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read demande un chemin absolu, comme read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run demande un nom de programme, comme run:docker",
  ["the build script {path} does not exist"] = "le script de build {path} n'existe pas",
  ["the content of a file is a string"] = "le contenu d'un fichier est une chaîne",
  ["the module {name} is generated twice"] = "le module {name} est généré deux fois",
  ["the names luna and std are luna's"] = "les noms luna et std sont ceux de luna",
  ["the source of a module is a string"] = "la source d'un module est une chaîne",
  ["{script} ended before it finished ({how})"] = "{script} s'est arrêté avant la fin ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ demande un script de build qui génère des fichiers (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "des motifs de @build/ et des sources ne se mélangent pas dans un appel",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "le module {name} est généré par build.lua et existe aussi en source : {path}",
  ["an environment variable's name is a string"] = "le nom d'une variable d'environnement est une chaîne",
  ["an input is the path of a file"] = "une entrée est le chemin d'un fichier",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} n'est pas disponible dans build.lua, qui tourne en bac à sable",
  ["use build.env(name)"] = "utilisez build.env(nom)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua ne peut pas charger de bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "écrire {path} n'est pas permis : build.lua n'écrit que dans build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "laisse build.lua télécharger (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programmes permis ; sans valeur : tous",
  ["variables build.lua may read; bare: any"] = "variables permises ; sans valeur : toutes",
  ["paths build.lua may read; bare: any"] = "chemins permis ; sans valeur : tous",
  ["give build.lua every permission"] = "accorde toutes les permissions",
  ["never ask for a permission: refuse it"] = "ne demande aucune permission : refuse",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} demande l'accès {kind} à \"{target}\".",
  ["{script} requests {kind} access."] = "{script} demande l'accès {kind}.",
  ["Requested by `{api}` at {where}."] = "Demandé par `{api}` à {where}.",
  ["Learn more at: luna --explain E1102"] = "En savoir plus : luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Relancez avec {flag} pour éviter cette question.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "Autoriser ? [y/n/A] (y = oui ; n = non, refuser ; A = autoriser toutes les permissions {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Réponse non reconnue : tapez y, n ou A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} demande l'accès {kind}{target} (E1102) : passez {flag}, ou ajoutez \"{entry}\" à allow dans [build] de Luna.toml",
  [" to {target}"] = " à {target}",
  ["archiving {what} failed (see the error above)"] = "archivage de {what} échoué (voir l'erreur ci-dessus)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] =
  "build.cc veut une table, comme { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc : std est un nom, comme c11 ou c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable veut une table, comme { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "le nom de module {name} est utilisé deux fois dans build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "le module natif {name} de build.lua ne se charge pas ici (E1108) : les benchmarks et les doctests ne le chargent pas",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call} : objects est la liste rendue par build.cc ou build.archive",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call} : le nom est fait de lettres, chiffres, _ . + et -",
  ["{call}: {field} is a list of strings"] = "{call} : {field} est une liste de textes",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch veut une table, comme { url = \"https://…\", sha256 = \"<64 chiffres hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch prend une URL http, https ou file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch : extract vaut true, ou { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install prend un fichier du projet, ou un que le script a fait ou écrit dans build.out : {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run lance luna, un programme du script, ou un autorisé par run:<nom>",
  ["build.run takes its options as a table"] = "build.run prend ses options dans une table",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run : cwd est un dossier du projet ou de build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "installé {files} dans {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] =
  "le fichier de {url} a le hash {got}, pas {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] = "ce projet n'a pas d'entrée Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "ce projet n'a ni entrée Lua ([build] entry = false) ni build script",
  ["{program} is not on PATH"] = "{program} absent du PATH",
  ["@std.build exists only in build.lua"] = "@std.build n'existe que dans build.lua",
  ["The program runs with your rights, outside the sandbox."] = "Le programme tourne avec tes droits, hors du sandbox.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call} : le flag {flag} n'est pas permis (E1103) : il pourrait lire ou écrire un fichier",
  ["{call}: a library is a name, as m or pthread (E1103)"] =
  "{call} : une bibliothèque est un nom, comme m ou pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call} : un chemin est une chaîne sans octet NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call} : {path} est un lien, et build.lua n'écrit pas à travers les liens (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call} : un mode est une chaîne (E1103)",
  ["a name has no control characters"] =
  "un nom n'a pas de caractères de contrôle",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "la copie de l'éditeur de ce que build.lua a fait n'est pas écrite : {path} est un lien ou pas un répertoire",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install n'écrit pas à travers un lien : {path} en est un (ou n'est pas un répertoire)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "le binaire n'est pas écrit à travers un lien : {path} en est un (ou n'est pas un répertoire)",
  ["the module name {name} clashes with {other} in build.lua"] =
  "le module {name} est en conflit avec {other} dans build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call} : une source est un fichier C ou C++ (.c, .cc, .cpp, .cxx), jamais de l'assembleur ni un en-tête : {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call} : le code de {path} contient {directive}, qui lit un fichier ou crée d'autres directives (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH est un nombre entier de secondes entre 0 et {max}, pas « {value} » (E1113)",
  ["a dependency name cannot be empty"] = "un nom de dépendance ne peut pas être vide",
  ["a table needs exactly one of version and commit"] = "une table veut exactement une de version et commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit doit avoir 7 à 40 chiffres hexadécimaux",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "doit être un tag de version comme v1.2.0 (ou une table avec commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: un nom git est <hôte>/<propriétaire>/<dépôt>",
  ["{name}: leave out the .git suffix"] = "{name}: retirez le suffixe .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: le chemin doit être des composants de lettres, chiffres, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: écrivez le nom sans schéma (github.com/propriétaire/dépôt)",
  ["no version of {name} satisfies every requirement:"] = "aucune version de {name} ne satisfait toutes les exigences :",
  ["{from} wants {requirement}"] = "{from} veut {requirement}",
  ["none"] = "aucune",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} n'a pas de version pour {requirement} (disponibles : {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "les exigences des dépendances changent sans cesse le choix des autres",
  ["{package} gives the module {module}, a name of @std"] = "{package} fournit le module {module}, un nom de @std",
  ["the module {module} is given by {first} and by {second}"] =
  "le module {module} est fourni par {first} et par {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] de Luna.toml n'est pas modifiable : {why}",
  ["a git package needs a commit"] = "un paquet git a besoin d'un commit",
  ["invalid name"] = "nom invalide",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "elle est en ligne ou avec des clés à points ; écrivez une table [dependencies]",
  ["line {n} has text after the value"] = "la ligne {n} a du texte après la valeur",
  ["line {n} is not a key and a value"] = "la ligne {n} n'est pas clé = valeur",
  ["line {n}: a value on one line was expected"] = "ligne {n} : valeur attendue sur une ligne",
  ["modules must be an array of strings"] = "modules doit être un tableau de chaînes",
  ["package must be an array of tables"] = "package doit être un tableau de tables",
  ["requires must be an array of strings"] = "requires doit être un tableau de chaînes",
  ["the package appears twice"] = "le paquet apparaît deux fois",
  ["the table appears twice"] = "la table apparaît deux fois",
  ["tree must be h1: and a base64 sha256"] = "tree doit être h1: et un sha256 en base64",
  ["version must be a string"] = "version doit être une chaîne",
  ["version {version} is not one luna knows (it knows {known})"] =
  "luna ne connaît pas la version {version} (il connaît {known})",
  ["{file}: {problem}"] = "{file} : {problem}",
  ["{text}: expected <name> <requirement>"] = "{text} : <nom> <exigence> attendu",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "l'arbre du cache {dir} a pour hash {actual}, pas {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] =
  "{path} : un nom avec saut de ligne ne va pas dans un arbre",
  ["{tree} is not in the cache"] = "{tree} n'est pas dans le cache",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} doit être téléchargé et --offline (ou LUNA_OFFLINE=1) interdit le réseau",
  ["{url}: HTTP {status}"] = "{url} : HTTP {status}",
  ["{url}: only https is allowed"] = "{url} : seul https est permis",
  ["{url}: the archive cannot be extracted: {error}"] = "{url} : l'archive ne peut pas être extraite : {error}",
  ["{url}: too many redirects"] = "{url} : trop de redirections",
  ["{url}: {error}"] = "{url} : {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "pas de commit {prefix} : un hash court ne trouve que les commits visés par un tag ou une branche ; utilisez les 40 chiffres",
  ["the commit {prefix} is ambiguous"] = "le commit {prefix} est ambigu",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} n'est pas un hôte dont luna sait tirer des archives (GitHub, GitLab, Forgejo et Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} n'annonce pas de HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} n'a pas le commit {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) n'est pas dans le cache et --offline (ou LUNA_OFFLINE=1) interdit le réseau",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version} : les fichiers servis par l'hôte ont pour hash {actual} et Luna.lock fixe {expected}",
  ["{name}: no such repository ({url})"] = "{name} : ce dépôt n'existe pas ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url} : pas un dépôt git (la réponse n'est pas le protocole HTTP intelligent de git)",
  ["a git repository at a commit"] = "un dépôt git à un commit",
  ["never use the network (an error for what must be fetched)"] = "sans réseau (erreur si un téléchargement est requis)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "pas de Luna.toml ici ni au-dessus : lancez `luna add` dans un projet (luna init en crée un)",
  ["note:"] = "note :",
  ["nothing to change"] = "rien à changer",
  ["the latest tag of a git repository"] = "le dernier tag d'un dépôt git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} n'a pas de tags semver : épinglé à la branche par défaut en {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} est déjà une dépendance (luna add {name}@latest la met à jour)",
  ["{name} is named twice"] = "{name} apparaît deux fois",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name} : l'arbre donne d'autres modules que Luna.lock ({actual} au lieu de {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ veut une version, un commit ou latest",
  ["{package} already gives the module {module}"] = "{package} fournit déjà le module {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} n'est ni un tag de version ni un commit",
  ["not empty or 0: no network, only the cache"] = "non vide et pas 0 : pas de réseau, cache seul",
  ["Luna.lock is not in luna's form"] = "Luna.lock n'a pas la forme de luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "Luna.lock manque une dépendance de Luna.toml : lancez luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Aligne Luna.toml et Luna.lock sur le code",
  ["add, remove and check what the code needs"] = "ajoute, retire et vérifie ce que le code demande",
  ["and {n} more"] = "et {n} de plus",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "ne change rien : liste ce qui changerait, code 1 si quelque chose changerait",
  ["for CI: change nothing, fail if anything would change"] =
  "pour la CI : ne change rien, échoue si quelque chose changerait",
  ["luna tidy would change {n} thing(s)"] = "luna tidy changerait {n} chose(s)",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "pas de Luna.toml ici ni au-dessus : lancez `luna tidy` dans un projet (luna init en crée un)",
  ["nothing requires it"] = "rien ne l'exige",
  ["required at {place}"] = "exigé à {place}",
  ["the module {module} is required but no dependency gives it"] =
  "le module {module} est requis mais aucune dépendance ne le fournit",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] =
  "{api} demande l'accès {kind}{target} (E1102) : passez {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "le miroir des dépendances n'est pas écrit à travers un lien : {path} en est un (ou n'est pas un répertoire)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "un autre luna (processus {pid}) modifie les dépendances de ce projet ; attendu {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml n'est pas du TOML valide",
  ["the result would not be valid TOML ({why})"] = "le résultat ne serait pas du TOML valide ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "le résultat ne dirait pas ce qui était voulu (un [dependencies] dans une chaîne multiligne ?)",
  ["must not contain control characters, quotes or backslashes"] =
  "ne doit contenir ni caractères de contrôle, ni guillemets, ni antislashs",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name} : la version, le commit ou l'exigence a un caractère qu'on ne peut pas écrire dans Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "les dépendances demandent plus de {max} paquets : luna arrête de les résoudre",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dépendances semblent inutilisées, aucune n'est retirée : le code requiert des modules par un nom que luna ne lit pas :",
  ["kept: {names}"] = "reste : {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "le build.lua de {package} génère le module {module}, {why}",
  ["the project's build.lua"] = "le build.lua du projet",
  ["a name that {who} has"] = "un nom que {who} a",
  ["a name of @std, luna or Lua"] = "un nom de @std, luna ou Lua",
  ["which is not under a name the package owns ({names})"] = "qui n'est pas sous un nom du paquet ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS : {entry} n'est pas host=<base http locale>",
  ["{first} and {second} both generate the file {path}"] = "{first} et {second} génèrent le même fichier {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] =
  "impossible de garantir le miroir des dépendances : {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "le cache est privé à son utilisateur : {path} est un lien, appartient à quelqu'un d'autre ou est modifiable par tous ; corrigez son propriétaire et son mode, ou donnez à LUNA_CACHE_DIR un dossier à vous",
  ["commit must be 40 hexadecimal digits"] = "commit : 40 chiffres hex",
  ["line {n}: {name} is written twice"] = "ligne {n} : {name} en double",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "les dépendances : <hôte>/<chemin>, avec @version, @commit ou @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} n'est pas <hôte>/<chemin>, le nom d'un dépôt git",
  ["a git repository, in the 1.x series"] = "un dépôt git, de la série 1.x",
  ["name its source: luna add <host>/<path>"] = "nommez sa source : luna add <hôte>/<chemin>",
  ["Add dependencies: git repositories"] = "Ajoute des dépendances : dépôts git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Lance le REPL : du Lua que vous tapez, avec ses résultats",
  ["interrupted"] =
  "interrompu",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "historique non écrit : les entrées de cette session sont perdues ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help pour l'aide",
  ["search"] =
  "cherche",
  ["no match"] =
  "aucun",
  ["{usage} needs an argument"] =
  "{usage} demande un argument",
  ["{name} is not loaded"] =
  "{name} n'est pas chargé",
  ["no module is loaded from the project"] =
  "aucun module du projet n'est chargé",
  ["reloaded: {names}"] =
  "rechargé : {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "les modules natifs de build.lua ne peuvent pas être requis dans le REPL ({names}) : luna ne charge aucun objet partagé",
  ["no welcome and no goodbye"] =
  "sans accueil ni adieu",
  ["(error without a message)"] =
  "(erreur sans message)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "arrête une entrée après ce nombre de secondes (défaut : sans limite)",
  ["July 20, 1969 A.D."] =
  "20 juil. 1969",
  ["Here Men from the Planet Earth"] =
  "Ici des hommes de la planète Terre",
  ["First set Foot upon the Moon"] =
  "ont posé le pied sur la Lune",
  ["We came in Peace for all Mankind"] =
  "Venus en paix pour toute l'humanité",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help pour l'aide · Ctrl-D pour quitter",
  ["{years} years ago today"] =
  "il y a {years} ans",
  ["Mission complete. Safe travels, astronaut."] =
  "Mission accomplie. Bon voyage, astronaute.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, nous avons eu un problème. Bon voyage, astronaute.",
  ["Keys"] =
  "Clés",
  ["move along the line"] =
  "parcourir la ligne",
  ["move by word"] =
  "par mot",
  ["cut a word, to the start, to the end"] =
  "coupe un mot, jusqu'au début, jusqu'à la fin",
  ["paste what was cut"] =
  "colle le coupé",
  ["add a line"] =
  "ajoute ligne",
  ["complete"] =
  "complète",
  ["history that starts with what is typed"] =
  "historique qui commence par la saisie",
  ["search the history"] =
  "chercher l'historique",
  ["clear the screen"] =
  "efface l'écran",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "efface la saisie, arrête ce qui tourne, ou quitte sur une ligne vide",
  ["quit on an empty line"] =
  "quitte sur une ligne vide",
  ["Commands"] =
  "Commandes",
  ["this help"] =
  "cette aide",
  ["the documentation of a name"] =
  "la documentation d'un nom",
  ["run a file in the session"] =
  "lance un fichier de la session",
  ["forget a module, or every project module"] =
  "oublie un module, ou tous ceux du projet",
  ["a new session"] =
  "nouvelle session",
  ["quit"] =
  "quitte",
  ["a host serves this project already"] =
  "un hôte sert déjà ce projet",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Ajoute des bibliothèques côté luna au projet du pont (luna add)",
  ["added [bridge] to {path}"] =
  "[bridge] ajouté à {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compile un binaire luna avec seulement ce que le pont utilise",
  ["built {path} ({count} @std modules)"] =
  "compilé {path} ({count} modules @std)",
  ["kept {path} as is"] =
  "{path} intact",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "pas de Luna.toml ici ni au-dessus : lancez d'abord `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "recharge les modules côté luna quand ils changent, et journalise chaque appel",
  ["run in the background (the log is in the host's directory)"] =
  "s'exécute en arrière-plan (le journal est dans le dossier de l'hôte)",
  ["Run luna beside an engine that embeds Lua"] =
  "Lance luna à côté d'un moteur qui embarque Lua",
  ["Run the host for the project in the current directory"] =
  "Lance l'hôte du projet du dossier courant",
  ["the build for {target} failed"] =
  "build de {target} échoué",
  ["the dependencies, as luna add takes them"] =
  "les dépendances, comme luna add les prend",
  ["the engine's project (default: the current directory)"] =
  "le projet du moteur (défaut : le dossier courant)",
  ["the host did not start: {message} (its log: {log})"] =
  "l'hôte n'a pas démarré : {message} (son journal : {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "le SDK, [bridge] et bridge/ dans game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "la cible, répétable (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Écrit le SDK dans le projet d'un moteur",
  ["wrote {path}"] =
  "{path} écrit",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (défaut), grouped, dot, json, svg ou treemap (ce qu'apporte chaque module)",
  ["for svg: down (default), right or radial"] = "pour svg : down (défaut), right ou radial",
  ["for svg: box (default) or dot"] = "pour svg : box (défaut) ou dot",
  ["write there (default: standard output)"] = "écrit là (défaut : la sortie standard)",
  ["expand @std: its modules, internal parts and native cores"] =
  "déplie @std : ses modules, parties internes et cœurs natifs",
  ["the packages of Luna.lock, not the modules"] = "les paquets de Luna.lock, pas les modules",
  ["what each module adds to a binary, and what removing it saves"] =
  "ce que chaque module ajoute à un binaire, et ce que le retirer économise",
  ["for --sizes: os/arch (default: the host)"] = "pour --sizes : os/arch (défaut : l'hôte)",
  ["for --sizes: what to optimize for (default: speed)"] = "pour --sizes : quoi optimiser (défaut : speed)",
  ["only what a module depends on and what uses it"] = "seulement ce dont un module dépend et ce qui l'utilise",
  ["cut the tree at N levels"] = "coupe l'arbre à N niveaux",
  ["the project's modules as a tree"] = "les modules du projet en arbre",
  ["a picture of the modules"] = "une image des modules",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "Le graphe vient des require littéraux que luna build trouve dans le bytecode ; rien n'est exécuté.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} n'est pas dans le graphe de ce programme (les parties de @std sont visibles avec --std)",
  ["--layout and --style are for --format svg"] = "--layout et --style sont pour --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps montre les paquets : ni fichier, ni --sizes, --focus, --std, --depth",
  ["--deps is shown as tree, dot or json"] = "--deps s'affiche en tree, dot ou json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} écrit une image : utilisez -o <fichier> ou redirigez la sortie",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps a besoin d'un projet : pas de Luna.toml ici ni au-dessus",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "ni fichier d'entrée ni Luna.toml ici ou au-dessus : donnez un fichier (luna graph app.lua) ou créez un projet (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "ce projet n'a pas d'entrée Lua ([build] entry = false) : donnez un fichier (luna graph src/app.lua)",
  ["no dependencies"] = "aucune dépendance",
  ["modules"] = "modules",
  ["cycles"] = "cycles",
  ["runtime (the Lua VM): {size}"] = "runtime (la VM Lua) : {size}",
  ["modules: {size}"] = "modules : {size}",
  ["depends on"] = "dépend de",
  ["nothing"] = "rien",
  ["project"] = "projet",
  ["packages"] = "paquets",
  ["what each module adds to a binary"] = "ce que chaque module ajoute à un binaire",
  ["line {n}"] = "ligne {n}",
  ["As a tree"] = "En arbre",
  ["write failed: {error}"] = "écriture ratée : {error}",
  ["own size"] = "taille",
  ["if removed"] = "si retiré",
  ["The module graph"] = "Graphe des modules",
  ["non-literal requires"] = "require non littéraux",
  ["what each module, @std's too, adds to a binary"] = "ce qu'ajoute chaque module, @std compris, au binaire",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Montre l'assemblage des modules : arbre, image, DOT, JSON",
  ["used by"] = "cité par",
  ["built {name} in {seconds} s"] = "{name} compilé en {seconds} s",
  ["built {made}"] = "fait {made}",
  ["in {into}"] = "à {into}",
  ["{n} target"] = { one = "{n} cible", other = "{n} cibles" },
  ["{n} object"] = { one = "{n} objet", other = "{n} objets" },
  ["build.summary takes a table with at least made = \"…\""] = "build.summary prend une table avec au moins made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary : message nomme {name}, qui n'est pas un champ",
  ["resolve"] = "résoudre",
  ["compile"] = "compiler",
  ["link"] = "lier",
  ["compile runtime"] = "compiler runtime",
  ["compile {module} ◆"] = "compiler {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary : {field} ne peut pas être vide",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary : {field} doit être un entier (0 ou plus)",
  ["build.summary: {field} must be text"] = "build.summary : {field} doit être du texte",
  ["build.summary: {field} is not a field"] = "build.summary : {field} n'est pas un champ",
  ["build.summary is called once"] = "build.summary : un seul appel",
  ["generated"] = "généré",
  ["not fetched"] = "non récupéré",
  ["some dependencies are not fetched: luna tidy fetches them"] =
  "des dépendances ne sont pas récupérées : luna tidy les récupère",
  ["not in Luna.lock"] = "absent de Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} est un module du programme : -o écraserait votre code",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t et -O servent à --sizes (et --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml a des [dependencies] mais il n'y a pas de Luna.lock : lancez luna tidy pour les résoudre et les figer",
  ["a module name may only hold letters, digits, _, . and -"] =
  "un nom de module n'admet que lettres, chiffres, _, . et -",
}
