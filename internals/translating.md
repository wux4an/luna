# Translating luna's documentation

The terms and rules every translation of `docs/` follows (es, pt, fr, it, ro, ca). Words that developers
of a language say in English stay in English; Lua concepts follow the Lua 5.1 manual's translations; and a
word the CLI catalogs (`src/i18n/<lang>.lua`) already use is the word the docs use. Section 1 is the
final word: where a table in section 4 differs, section 1 wins. The "replace" columns list the forms that
were found and replaced on 2026-11-10, so a reviewer can grep for them.

## 1. Decisions

1. **toolchain** stays English in ALL six languages, French included ("la toolchain"). Replace
   "cadena de herramientas", "chaîne d'outils", "chaîne de compilation", etc.
2. **target bundle / bundle** stays English in ALL six languages: "el bundle del target" (es),
   "o bundle do alvo" (pt), "le bundle de la cible" (fr), "il bundle del target" (it),
   "bundle-ul țintei" (ro), "el bundle de l'objectiu" (ca). Replace paquete/pacote/paquet/pacchetto/
   pachet/lot when they mean a target bundle. (The project's package name stays translated.)
3. **target** uses the CLI's word per language: es "target", pt "alvo", fr "cible", it "target",
   ro "țintă", ca "objectiu". In es, the link texts "Destinos y modos de optimización" become
   "Targets y modos de optimización" (match the target page's title exactly).
4. **runtime** stays English everywhere (noun). "at run time" may stay translated.
5. **flag** (`--watch`): es, pt, it, ca "flag"; fr "option"; ro "opțiune". An option-table key is
   "opción/opção/option/opzione/opțiune/opció".
6. **build** (`luna build`, to build a program): compilar / compilar / compiler / compilare /
   a compila / compilar. "construir" and similar keep their plain sense: self-hosting (the compiler building itself)
   and making something, as in the title "Build a real program" ("Construye un programa real").
7. **raise**: es "lanzar", pt "gerar", fr "lever", it "sollevare", ro "a ridica", ca "llançar".
8. **array**: es/pt/ca "lista", fr "liste", ro "listă", it "array". A Lua table: tabla/tabela/table/
   tabella/tabel/taula. fr: never "tableau" for a Lua table or an array; "tableau" only for a table
   of data in prose (a Markdown/HTML table): prefer "table HTML" for HTML.
9. **directory/folder**: one word, the CLI's: directorio / diretório / dossier / directory / director /
   directori (replace carpeta/pasta/cartella).
10. **time limit**: "límite de tiempo" (es), "limite de tempo" (pt), "límit de temps" (ca).
11. **handler**: es "manejador", pt "manipulador", fr "gestionnaire", it "handler", ro "handler",
    ca "gestor".
12. **Code comments**: translate prose comments inside code blocks (`-- ...`), never code, strings the
    program prints, `-->` results, `---@` annotations or command output. Code is otherwise
    byte-identical to the English page.
13. Keep English in all: script, benchmark, snapshot, lint/linter, shell, bytecode, upvalue, yield
    (the Lua concept), socket, sandbox, doctest, hook, fixture, mock, spy, glob, hash, token, middleware,
    worker, pipeline, CLI, parser (it/ro), traceback (fr: "trace d'appels" with `traceback` glossed
    once is fine).
14. Lua concepts follow the Lua 5.1 manual translations: metatabla/metatabela/métatable/metatabella/
    metatabel/metataula; corrutina/corrotina/coroutine/coroutine/corutină/corrutina. "chunk" (a Lua
    chunk) stays English in every language.

## 2. General rules

1. Never translate: code blocks (except comments, see 4), inline code, identifiers, `@std.x` names, module and
   function names, CLI commands and flags (`--watch`), option keys, error and lint codes (`E0201`, `L1002`) and
   their names (`call-nil`), file names (`Luna.toml`, `todos.json`), environment variables, target names
   (`linux/arm64`), URLs, version numbers, output of programs and of `luna --help` (a `text` block).
2. Keep the Markdown structure exactly: same headings (same levels and order), same number of paragraphs, list
   items, table rows and code blocks; same front matter keys and the same `order`; translate only `title`.
   (The audit found 0 structural differences today: keep it that way.)
3. Links: keep every target, relative, with the `.md` extension and no language suffix (`../guides/files.md`);
   luna doc picks the language itself. An anchor (`file.md#slug`) follows the translated heading of the target
   page in the same language (it is the slug of that heading; check it after translating). Translate link text.
4. Comments in code blocks: translate prose comments (`-- ...`, `--- ...` explanations). Keep `---@param`,
   `---@return` and other annotations, the text after `-->` (it is output the program prints), strings the
   program prints, and `luna --help` / error output. (Today comments are translated in most pages and left in
   English in `projects/todo`, `projects/shortener`, `projects/digest`, `start/editors`, `guides/document`,
   in all six languages: see missing-stale.md.)
5. Inline code is untouched even when it contains English words. Words in code font that name a Lua concept
   in prose ("a `table`") are written as the translated word without code font ("una tabla").
6. A translated term that is also an English loanword: write it plain, no italics, no quotes. First use of a
   loanword on a page may get the translation in parentheses only when this glossary says "gloss" below.
7. Plural: loanwords take the language's plural (es/pt/fr/ca add -s: "scripts", "benchmarks"; it is invariable:
   "i test", "gli script"; ro keeps the English form with a hyphenated article or suffix: "script-ul", "benchmark-uri",
   "lint-uri").
8. One word per thing (internals/writing.md section 2): module, function, method, table, array, string, path,
   file, script, program, binary, project, target, raise, error convention. The table of section 3 gives the word
   per language. Never use a second word for the same thing on the same page, even to vary the prose.
9. Register: informal "you" like the English: es tú ("Consulta"), pt você ("Rode"), fr vous, it tu ("Esegui"),
   ro tu ("Rulează"), ca tu/vós is mixed today (ca uses both "Llegiu" and "Escriu"; choose tu: imperative
   singular, as es and it do). fr and ca currently mix tu/vous in places: check when editing.
10. Sentence-case headings, American-style serial comma does not apply (use each language's punctuation),
   ISO dates and "64 KiB"-style numbers stay as in English (digits, space, unit).
11. Do not translate product and standard names: Lua, LuaLS, Clang, LLVM, LLD, musl, SQLite, HTTP, JSON, TOML,
   YAML, Markdown, Docker, xmake, Linux, macOS, Windows, WebAssembly, Alpine, Unicode.
12. English words that are programmers' common words in all six languages stay English: see the shared table.

## 3. Words that stay in English in every language (shared table)

All six languages keep these as they are written in English. A "found" column only lists a translated form
the current docs use instead.

| English | Keep | Found now that must be replaced | Notes |
|---|---|---|---|
| runtime | keep (noun, "the Lua runtime") | es "tiempo de ejecución" 6, pt "tempo de execução" 5, it "tempo di esecuzione" 5, ca "temps d'execució" 2 (and no fr/ro). Keep "en tiempo de ejecución" / "a runtime" only for the adverb "at run time" (it: "a runtime" as the CLI) | CLI keeps runtime in all six |
| script | keep | none (counts 100 es/pt/fr/it/ca, 37 ro) | A file run by `luna run`. Never "guion"/"roteiro" |
| benchmark | keep | ca "proves de rendimiento" 1 | plural: es/pt/fr/ca "benchmarks", it invariable "benchmark", ro "benchmark-uri" |
| traceback | keep in es, pt, it, ro, ca; fr: "trace d'appels" (gloss `traceback` on first use) | none | |
| middleware | keep | none (9 everywhere) | invariable; ro "middleware" |
| snapshot | keep (es/pt/fr/it/ca "snapshots", ro "snapshot-uri") | fr "instantané" 4, ca "instantània" 2 (+ fr "snapshots" 1) | It is `@std.test`'s API name |
| lint, linter | keep both | none (lint 38-48, linter 19-20 in every language) | "lint" = a check or its message; "linter" = the tool. Plural "lints" (ro "lint-uri") |
| shell | keep | none (17 each) | |
| bytecode | keep | none | never "código de bytes" |
| upvalue | keep | none | Lua 5.1 manual terms for Lua concepts |
| yield (the Lua concept, `coroutine.yield`) | keep | verbs "ceder/cedere/céder/cedir" 1 each | write "un yield dentro de pcall" |
| socket | keep | none | |
| sandbox | keep | none (3 each) | |
| doctest | keep | es "prueba de documentación" 1, pt/fr/it/ro/ca: glossary entry uses it too: align the glossary page (`help/glossary.L.md`) with "doctest" | |
| hook, fixture, mock, spy, glob, hash, digest, token | keep | fr "crochets" 2, es/pt "ganchos" 1, ca "ganxos" 1, fr "jetons" 3, ca "fitxes" 1, es "fichas" 1 | `@std.test` hooks; tokens of a parser |
| CLI | keep the acronym | es "línea de comandos" 17 is fine as the long form | Write "la línea de comandos" for command line, "CLI" for the interface |
| cache (noun) | keep except es "caché" and ca "memòria cau" (see tables) | | |
| toolchain | keep in es, pt, it, ro, ca (CLI does too); fr "chaîne d'outils" | es "cadena de herramientas" 2, fr "chaîne de compilation" 2 | |
| timeout (option or error name `timeout`) | keep "timeout" when it names the option or the error code | The English prose also says "time limit": translate that: es "límite de tiempo" (found "tiempo límite" 9), pt "limite de tempo" (found "tempo limite" 4), fr "délai" (found 5; ok), it "limite di tempo" (found 9; ok), ro "limită de timp" (9; ok), ca "límit de temps" (found "temps límit" 11) | CLI keeps "timeout" in all |

## 4. Per language

Columns: English | Keep in English? | Form to use | Forms found now that must be replaced (count) | Notes.
"ok" means the docs are already consistent with the form. CLI = what `src/i18n/<lang>.lua` uses.

### 3.1 Spanish (es)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| binary (made by `luna build`) | no | binario (142) | none | the `luna` program itself is "ejecutable" in the English source too (28): leave, but if English changes to "binary", follow it |
| target | yes | target (83); title "Targets" | "destino(s)" 3 (links "Destinos y modos de optimización" in `guides/size.es.md:48`, `guides/native.es.md:70`; the page is titled "Targets y modos..."); "plataforma" 3 | "destino" is correct only for "destination" (carpeta de destino). CLI: target |
| target bundle | no | paquete (del target) 21 | none | never "bundle"; `xmake bundle` is code |
| cache | no | la caché (feminine, with accent, 22) | none | CLI: caché. Not "cache" |
| handler | no | manejador (13) | "controlador" 2 is the Clang driver: use "driver" in code font or "controlador de Clang" only for the driver | |
| thread | no | hilo (5) | none | |
| task (`@std.async`, `luna task`) | no | tarea (130) | none | |
| test | no | prueba (121) | "test(s)" 1 | CLI: prueba. File names `*_test.lua` stay |
| file | no | archivo (376) | none | the same word is used for tar/zip "archive": write "archivo `tar`" / "archivo zip" |
| directory / folder | no | directorio (80) | "carpeta" 32 (English source says "folder" 32 times: align English or translator picks directorio) | CLI: directorio. One word: directorio |
| path (a string) | no | ruta (83) | none | HTTP "route": "ruta" too: write "ruta HTTP" when ambiguous |
| string | no | cadena (54) | none | CLI uses "texto" for string in error text (`debe ser un texto`): reported. "text" (prose) = "texto" |
| array | no | lista (50) | "arrays" 10, "arreglo" 2, "secuencia" 2 | CLI: lista. Table = "tabla" (86). Reserve "array" for code font |
| table | no | tabla (86) | none | metatable: "metatabla" (Lua manual es) |
| module | no | módulo (144) | none | |
| library | no | biblioteca (57) | "librería" 0 | |
| raise (an error) | no | lanzar un error ("lanza un error" 12) | "produce un error" 1 | Lua manual es also uses "lanza". Not "genera/levanta" |
| error | no | error | none | |
| build (verb of `luna build`) | no | compilar ("compila" 82, "compilar" 41) | "construir/construye" for luna build: `Construye un programa real` (title of `projects/index`, 3 pages), "construye" used 36 times, some for the compiler itself ("el compilador se construye a sí mismo": ok, that is self-hosting, keep) | rule: `luna build` = compilar; "construir" only for self-hosting/the generation chain. CLI: compila |
| compile (C code) | no | compilar | none | same word as build; fine |
| link (symlink) | no | enlace simbólico; hyperlink: enlace | | `enlazador` 3 for the linker (ok) |
| flag (`--watch`) | yes | flag | "bandera(s)" 14 | option-table key = "opción" (73, ok). CLI says "opción no válida" for an unknown flag: acceptable |
| coroutine | no | corrutina (6) | "corutina" 0 | Lua manual es spelling |
| chunk | yes (code), prose "fragmento" | fragmento (2) | | `main chunk` in traceback is code |
| header (HTTP) | no | cabecera (14) | "encabezado" 7, "headers" 3 in prose | MDN es: cabecera |
| request / response | no | petición (32) / respuesta | "solicitud" 0 | |
| query (SQL) | no | consulta (64) | none | |
| template | no | plantilla (31) | none | |
| pattern (Lua/glob) | no | patrón (32) | none | |
| regular expression | no | expresión regular (5) | | `regex` only in code |
| log (noun) | no | registro (17) | "log(s)" 2 | `LUNA_LOG` is code |
| default (`por defecto`) | no | por defecto (62) | none | CLI the same |
| watch (`--watch`) | no | vigilar ("vigila" 3) / "observar" 3 | "observa" 3 (`fs.watch`: "observa archivos") | pick "vigilar" for `--watch` and `fs.watch`; luna run --watch: "el vigilante" |
| event loop | no | bucle de eventos (3) | | |
| scheduler | no | planificador (2) | | |
| task group, channel | no | grupo, canal | | |
| worker | yes | worker | | none in prose today; 'trabajo en varios hilos' for the cookbook title |
| pipeline | yes | pipeline (0 in prose today; "tubería" 1) | "tubería" 1 | the word also exists in the English source; keep "pipeline" |
| static (binary) | no | estático (24) | | |
| source code | no | código fuente (11) | | |
| input / output | no | entrada (45) / salida (54) | | `entrada` also = "entry" (project entry): write "punto de entrada" for entry |
| parser | no | analizador (6), "analizar" (5) | "parser" 0 | |
| formatter | no | formateador (5) | | |

### 3.2 Portuguese (pt, Brazil)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| binary | no | binário (147) | none | luna itself "executável" 28 (same as es) |
| target | no (diverges from es/it) | alvo (91) | "destino" 5 (check: those that mean target), "plataforma" 3; "target" 0 | CLI: alvo. Good, consistent |
| target bundle | no | pacote (21) | none | `xmake bundle` code |
| cache | yes | cache (22) | none | CLI: cache; masculine "o cache" |
| handler | no | manipulador (4) | "handler(s)" 7, "tratador" 2 | MDN pt-BR: manipulador. Fix `std/web`, cookbook pages |
| thread | yes | thread (5) | none | |
| task | no | tarefa (135) | none | |
| test | no | teste (114) | none | |
| file | no | arquivo (378) | none (Brazil; not "ficheiro") | |
| directory / folder | no | diretório (81) | "pasta" 31 (same note as es: English says "folder") | CLI: diretório |
| path | no | caminho (78) | none | HTTP route: "rota" (12) |
| string | yes | string (29) | none | Lua manual pt uses "string". "cadeia" 8 is "cadeia de gerações" (chain): ok. Text = "texto" |
| array | no | lista (58) | "array(s)" 11, "sequência" 2 | CLI: lista |
| table / metatable | no | tabela (86) / metatabela | none | |
| module / library | no | módulo / biblioteca (58) | none | |
| raise | no | gerar um erro ("gera" 6+2) | "levanta" 4 | Lua manual pt: "gera um erro" |
| build | no | compilar ("compila" 37, "compilar" 23, "compilação" 43) | "construir/constrói" 21 (not self-hosting ones; `Construa um programa real`) | CLI: compila. "construir" only for self-hosting |
| flag | yes | flag (5 now) | "opção" 36+48 for CLI flags (keep opção for option-table keys) | |
| coroutine | no | corrotina (5) | "coroutines" 1 | Lua manual pt spelling |
| chunk | yes | chunk (1) | "trecho" 1 | |
| header | no | cabeçalho (21) | "header(s)" 3 | MDN pt-BR |
| request | no | requisição (28) | "pedido" 3 | |
| query | no | consulta (12) | "query" 2 | |
| template | yes | template (31) | "modelo" 0 | |
| pattern | no | padrão/padrões (22) | | ambiguity with "padrão" = default (117): for default write "padrão" only in "por padrão"/"valor padrão" |
| log | yes | log (16) | "registros" 2 | |
| link | yes | link (20); symlink "link simbólico" | | |
| timeout | see shared | limite de tempo | "tempo limite" 4 | |
| watch | no | observar ("observa" 1) / "vigiar" 4 | choose "observar" for `--watch` | |
| static | no | estático (24) | | |
| event loop | no | laço de eventos (3) | | |
| scheduler | no | escalonador (2) | | |
| default | no | padrão (117) | | |
| source code | no | código-fonte (12) | | |
| parser | no | analisador (6) | "analisar" ok | |
| formatter | no | formatador (5) | | |

### 3.3 French (fr)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| toolchain | no | chaîne d'outils | "chaîne de compilation" 2 | CLI says only "ses outils": reported (docs should say "chaîne d'outils" at first use, *toolchain* in parentheses) |
| runtime | yes | runtime | none | |
| binary | no | binaire (143) | none | "exécutable" 28 same as es |
| target | no | cible (94) | "target(s)" 1 | CLI: cible |
| target bundle | yes | bundle (de la cible) | "paquet" 14, "lot" 1 (bundle 7) | the English word is "bundle" and fr devs say "bundle"; "paquet" reads as package (the CLI uses "paquet" only for the project package name). This is one rule for fr, it, ro; es, pt, ca use paquete/pacote/paquet today and can stay if the team prefers a translation (decide once) |
| cache | yes | cache (23) | none | masc. |
| handler | no | gestionnaire (15) | none | |
| thread | yes | thread (5) | "fil" 1 | |
| task | no | tâche (137) | "task" 1 | |
| test | yes | test (113) | "essai" 3 | |
| file | no | fichier (370) | none | |
| directory / folder | no | dossier (112) | "répertoire" 1 | CLI: dossier |
| path | no | chemin (74) | none | HTTP route: "route" |
| string | no | chaîne (53) | none | "chaîne" also means chain (generations chain): add "de caractères" on first use if ambiguous |
| array | no | liste (56) | "tableau(x)" 17 (arrays and HTML/CSV/test tables) | fr uses "tableau" for array, for an HTML table and for a case table. Rule: Lua table = "table" (82); array = "liste"; HTML table = "table HTML". CLI: liste |
| table | no | table (82) | none | metatable: "métatable" |
| module / library | no | module (146) / bibliothèque (58) | | |
| raise | no | lever une erreur ("lève" 12) | "lance" 100 means "run" (lancer un script): ok, keep; but check `lance une erreur` | CLI: n/a. Rule: raise = lever; run = lancer/exécuter, one word per thing |
| run (a script) | no | exécuter / lancer | mixed: "lance" 100, "exécute" 73 | pick "exécuter" for `luna run` and "lancer" only for processes/servers. CLI: "lance" for tasks; reported |
| build | no | compiler (luna build) | "construire/construit" 27+55 (some for "built from sources"): `Construire un vrai programme`; keep "construire" only for self-hosting | CLI: compile |
| flag | no | option (84) | "flag(s)" 2, "drapeau(x)" 3 | one word, option, for flag and option-table key (the CLI does too); write "l'option `--watch`" |
| coroutine | no | coroutine | | |
| chunk | no (prose) | fragment | "chunk" 1, "morceaux" 12 (these mean pieces of data, ok: "par morceaux"), "fragments" 1 | |
| header | no | en-tête (23) | "header(s)" 3 | |
| request | no | requête (45) | | SQL query is also "requête" (23): write "requête SQL" for query, "requête HTTP" for request |
| template | no | gabarit (20) | "modèle" 12 (`start/editors.fr.md`: ".lt template files" → "fichiers de gabarit") | modèle is ambiguous (model/pattern) |
| pattern | no | motif (18) | "modèle" 6 | Lua manual fr "motif" |
| log | no | journal (11+5) | "logs" 1 | `LUNA_LOG` code |
| snapshot | yes | snapshot | "instantané" 4 | |
| timeout | see shared | délai (5) | | |
| link | no | lien (20); symlink "lien symbolique" | | |
| watch | no | surveiller | | |
| default | no | par défaut | | |
| source code | no | code source | | |
| static | no | statique (23) | | |
| event loop | no | boucle d'événements (3) | | |
| scheduler | no | ordonnanceur (2) | | |
| parser | no | analyseur (2) / analyser (15) | | |
| formatter | no | formateur (5) | | |
| middleware | yes | middleware | "intergiciel" 0 | |

### 3.4 Italian (it)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| binary | no | binario (142) | none | "eseguibile" 28 as es |
| target | yes | target (91) | "destinazione" 4, "piattaforma" 3 | CLI: target; invariable |
| target bundle | yes | bundle (11) | "pacchetto" 10 | replace pacchetto (CLI: bundle) |
| cache | yes | cache | | fem. "la cache" |
| handler | yes | handler (6) | "gestore" 3 | |
| thread | yes | thread | | |
| task | yes | task (121) | "attività" 0 | invariable |
| test | yes | test (114) | "prova" 3 | invariable |
| file | yes | file (370) | | invariable |
| directory / folder | yes | directory (80) | "cartella" 33 | CLI: directory |
| path | no | percorso (71) | | |
| string | no | stringa (17) | "string(s)" 2 | |
| array | yes | array (11) | "lista" 6 for arrays, "sequenza" 2 | CLI: array. "lista" only for plain English "list" |
| table | no | tabella (86) | | metatable: "metatabella" |
| module / library | no | modulo (74) / libreria (58) | | "libreria" is the Italian dev usage (also CLI) |
| raise | no | sollevare un errore ("solleva" 7) | "genera un errore" 6+3, "produce" 1 | one word: solleva |
| build | no | compilare ("compila" 84) | "build" 12 (as a noun "la build" is acceptable; keep only in code) , "costruire" 8 | CLI: compila |
| flag | yes | flag (39) | "opzione" 50 (keep for option-table keys) | CLI says "opzione ignota" |
| coroutine | yes | coroutine (6) | | Lua manual it; plural "coroutine" |
| chunk | yes | chunk (1) | "blocchi di codice" 1 | |
| header (HTTP) | no | intestazione (16) | "header" 8 | |
| request | no | richiesta (34) | | |
| query | yes | query (14) | | |
| template | yes | template (31) | "modello" 2 | |
| pattern | yes | pattern (25) | | "schema" is for database schema (9): keep |
| log | yes | log (16) | | |
| timeout | see shared | timeout / "limite di tempo" | | both fine |
| link | yes | link (23) | | |
| watch | no | osservare ("osserva" 8) | | |
| input / output | yes | "output" 38, "input" 13 | "ingresso" (entry point "punto di ingresso") | CLI: ingresso/uscita for input; docs use input/output: align: input/output in prose, "punto di ingresso" for entry |
| event loop | no | event loop (2) | "ciclo di eventi" 1 | |
| scheduler | yes | scheduler | | |
| default | yes | default (CLI "default") | "predefinito" | |
| parser | yes | parser (6) | "analizzare" ok as verb | |
| formatter | no | formattatore (5) | | |
| source code | no | codice sorgente | | |
| static | no | statico | | |

### 3.5 Romanian (ro)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| binary | no | binar (140) | none | "executabil" 28 as es |
| target | no | țintă (77) | "target(uri)" 3, "platformă" 2 | CLI: țintă |
| target bundle | yes | bundle (pl. "bundle-uri") | "pachet" 12 (bundle 4): choose bundle | |
| cache | yes | cache ("cache-ul") | | |
| handler | yes | handler (13) | "gestionar" 1 | |
| task | no | sarcină (96) | "task(uri)" 7 | CLI: sarcină |
| test | yes | test / teste | | |
| file | no | fișier (287) | | diacritics: ș ț (comma-below), never ş ţ |
| directory / folder | no | director (95) | "folder" 0 | |
| path | no | cale / căi (49) | | |
| string | no | șir (39), "șir de caractere" at first use | "string" 0 | |
| array | no | listă (27) | "tablou" 11, "secvență" 2 | CLI: listă. Table = "tabel" (78); "tablou de șiruri" → "listă de șiruri" |
| table | no | tabel (78) | | metatable: "metatabel" |
| module / library | no | modul / module (105) / bibliotecă (49) | | |
| raise | no | a ridica o eroare ("ridică" 15) | "generează" 6 | |
| error | no | eroare / erori | | |
| build | no | a compila ("compilează" 46) | "construi" 6, "build" 20 (the English noun/verb, e.g. "build-ul" in prose) | CLI: compilează |
| flag | no | opțiune (38) | "flag(uri)" 2, "indicator" 1 | one word, opțiune, for both flag and option-table key (CLI does the same); write "opțiunea `--watch`" so the flag is clear |
| coroutine | no | corutină (4) | | |
| chunk | yes | chunk (1) | | |
| header | no | antet (15) | "header" 1 | |
| request | no | cerere (22) | | |
| template | no | șablon (22) | | |
| pattern | no | tipar (8) | "model(e)" 8 (for glob patterns: "modele glob" in `reference/toml.ro.md`) | "model" is ambiguous |
| log | no | jurnal (7) | "log(uri)" 1 | |
| timeout | see shared | limită de timp (9) | "timeout" 1 ok when naming the option | |
| watch | no | a urmări ("urmărește" 13) | | |
| debug | no | depanare (8) | | |
| link | yes | link (11 incl. product word "linkuri") | | symlink "legătură simbolică" |
| input / output | no | intrare / ieșire | | |
| scheduler | no | planificator | | |
| event loop | no | buclă de evenimente (2) | | |
| default | no | implicit | | |
| parser | yes | parser | | |
| formatter | no | formatator | | |

### 3.6 Catalan (ca)

| English | Keep EN? | Use | Replace (found now) | Notes |
|---|---|---|---|---|
| binary | no | binari (139) | none | "executable" 28 as es |
| target | no | objectiu (89) | "target(s)" 4, "plataforma" 2 | CLI: objectiu. Also "objectiu" = goal elsewhere: ok |
| target bundle | no | paquet (21) | none | |
| cache | no | memòria cau (22) | "cache" 0 | CLI: memòria cau / la cau |
| handler | no | gestor (15) | none | |
| thread | no | fil (4) | "threads" 0 | |
| task | no | tasca (56) | none | |
| test | no | prova (58) | "tests" 1 | CLI: prova |
| file | no | fitxer (368) | "arxiu" 10: mostly "archive" (tar/zip) = ok; use "arxiu" only for archive | |
| directory / folder | no | directori (79) | "carpeta" 3 | |
| path | no | camí (11) / for HTTP route "ruta" (16) | | OK: but "camins de cerca" fine |
| string | no | cadena (18) | | text = "text" |
| array | no | llista (5) | "seqüència" 1 | CLI: llista |
| table | no | taula (26) | | metatable: "metataula" |
| module / library | no | mòdul / biblioteca (9) | | |
| raise | no | llançar un error ("llança" 7) | "genera" 6+ | |
| build | no | compilar ("compila" 93) | "construir" 12 | CLI: compila |
| flag | yes | flag | "indicador(s)" 14 (flag 2) | "indicador" is rare in Catalan developer speech; use "flag" for `--x`, "opció" (37) for option-table keys. CLI says "opció no vàlida" for an unknown flag: acceptable |
| coroutine | no | corrutina (4) | | |
| header | no | capçalera (21) | "headers" 3 | |
| request | no | petició (14) | | |
| query | no | consulta (8) | | |
| template | no | plantilla (9) | | |
| pattern | no | patró / patrons (34) | | |
| log | no | registre (18) | "logs" 1 | |
| timeout | see shared | temps límit → "límit de temps" | "temps límit" 11 | |
| watch | no | vigilar ("vigila" 11) | | |
| link | no | enllaç (24) | | |
| debug | no | depuració | | |
| input / output | no | entrada / sortida | | |
| scheduler | no | planificador (2) | | |
| event loop | no | bucle d'esdeveniments (3) | | |
| default | no | per defecte | | |
| parser | no | analitzador | | |
| formatter | no | formatador | | |

