-- luna in Spanish: English (src/cmd/) -> translation (internals/specs/std-i18n.md);
-- i18n.check keeps each one within its English's width + 25 %.

return {
  ["- reads a program from standard input, and it is a terminal: pipe a program into it, or run luna repl"] =
  "- lee un programa de la entrada estándar, y es una terminal: pásale un programa por una tubería, o usa luna repl",
  ["-e needs the code to run: luna -e 'print(1 + 1)'"] =
  "-e necesita el código a ejecutar: luna -e 'print(1 + 1)'",
  ["run Lua code from the command line (`luna -` reads it from stdin): luna -e 'print(1 + 1)' [args]"] =
  "ejecuta código Lua de la línea de comandos (`luna -` lo lee de stdin): luna -e 'print(1 + 1)' [args]",
  [" (did you mean {name}?)"] = " (¿quizás {name}?)",
  ["(an empty git repository)"] = "(un repositorio git vacío)",
  [", {n} skipped"] = ", {n} omitidos",
  [", {n} todo"] = ", {n} pend.",
  ["--check and --fix need a project (a Luna.toml here or above)"] =
  "--check y --fix necesitan un proyecto (un Luna.toml aquí o encima)",
  ["--clear needs --watch"] = "--clear necesita --watch",
  ["--watch cannot watch standard input"] = "--watch no vigila la entrada estándar",
  ["--port needs --serve"] = "--port necesita --serve",
  ["-o needs a single target ({n} given): with several, each binary is <name>-<os>-<arch>"] =
  "-o necesita un solo target ({n} dados): con varios, cada binario es <name>-<os>-<arch>",
  ["8 files at a time, 10 s each"] = "8 archivos a la vez, 10 s cada uno",
  ["A Lua 5.1 runtime and toolchain in one static binary."] =
  "Un runtime de Lua 5.1 y su toolchain en un solo binario estático.",
  ["A name is the project's, then @std's; it needs a project. Files and @std work anywhere. See internals/specs/luna-doc.md."] =
  "Un nombre es del proyecto, luego de @std; necesita un proyecto. Archivos y @std funcionan en cualquier lugar. Ver internals/specs/luna-doc.md.",
  ["Ask for one: `luna doc <name>`."] = "Pide uno: `luna doc <nombre>`.",
  ["Ask for one: `luna doc @std.fs.read`. All of luna's documentation, as a site: `luna --tour`."] =
  "Pide uno: `luna doc @std.fs.read`. Toda la documentación de luna, como sitio: `luna --tour`.",
  ["C compiler (full Clang driver)"] = "Compilador de C (driver de Clang)",
  ["C++ compiler"] = "Compilador C++",
  ["Check Lua code for bugs and style (like Clippy)"] = "Revisa el código Lua: errores y estilo (como Clippy)",
  ["Compile a Lua program, or the project, into static executables"] =
  "Compila un programa Lua, o el proyecto, en ejecutables estáticos",
  ["Contents"] = "Contenido",
  ["Contents of this page"] = "En esta página",
  ["Copy and transform object files"] = "Copia y transforma archivos objeto",
  ["Create a project (Luna.toml, src/, tests/)"] = "Crea un proyecto (Luna.toml, src/, tests/)",
  ["Create and modify static libraries"] = "Crea y modifica bibliotecas estáticas",
  ["Deprecated"] = "Obsoleto",
  ["Description"] = "Descripción",
  ["Diagnostics are luna lint's (codes, levels, Luna.toml's [lint]) and formatting is luna fmt's. See docs/start/editors.md for each editor's configuration."] =
  "Los diagnósticos son los de luna lint (códigos, niveles, el [lint] de Luna.toml) y el formato, el de luna fmt. Ver docs/start/editors.md para configurar cada editor.",
  ["Display the structure of an ELF file"] = "Muestra la estructura de un archivo ELF",
  ["Make Windows import libraries"] = "Crea bibliotecas de importación",
  ["Document the project from its annotated Lua (or show one name)"] =
  "Documenta el proyecto desde su Lua anotado (o muestra un nombre)",
  ["Drop-in tools (same arguments as their LLVM/binutils counterparts)"] =
  "Herramientas integradas (mismos argumentos que sus pares de LLVM/binutils)",
  ["Errors"] = "Errores",
  ["Every documented name"] = "Nombres documentados",
  ["Existing files are never overwritten."] = "Nunca sobrescribe archivos existentes.",
  ["Extends {types}"] = "Extiende {types}",
  ["Fields"] = "Campos",
  ["Format Lua code in luna's style (Luna.toml's [fmt])"] = "Formatea código Lua al estilo de luna ([fmt] de Luna.toml)",
  ["Found in the code"] = "En el código",
  ["Functions"] = "Funciones",
  ["Generate the index of a static library"] = "Genera el índice de una biblioteca estática",
  ["Guides"] = "Guías",
  ["In a directory it looks for test_*.lua and *_test.lua, recursively and without entering hidden directories; a file given explicitly runs even if it does not match. Each file runs in its own process, as with `luna run`."] =
  "En un directorio busca test_*.lua y *_test.lua, de forma recursiva y sin entrar en directorios ocultos; un archivo dado explícitamente corre aunque no coincida. Cada archivo corre en su propio proceso, como con `luna run`.",
  ["Index"] = "Índice",
  ["Language"] = "Idioma",
  ["List the symbols of an object file"] = "Lista los símbolos de un archivo objeto",
  ["Lua {versions}"] = "Lua {versions}",
  ["LuaLS did not finish in {seconds} s"] = "LuaLS no terminó en {seconds} s",
  ["LuaLS failed (exit code {code}): {output}"] = "LuaLS falló (código {code}): {output}",
  ["LuaLS is not installed in {path} (build luna with xmake)"] =
  "LuaLS no está instalado en {path} (compila luna con xmake)",
  ["LuaLS's report cannot be read: {message}"] = "el informe de LuaLS no se lee: {message}",
  ["Markdown, one file per module, in [doc] output"] = "Markdown, un archivo por módulo, en [doc] output",
  ["Mentioned in:"] = "Mencionado en:",
  ["Menu"] = "Menú",
  ["Metamethods"] = "Metamétodos",
  ["Methods"] = "Métodos",
  ["Modules"] = "Módulos",
  ["Nothing matches the search."] = "Nada coincide con la búsqueda.",
  ["Nothing to document here yet."] = "Aún no hay nada que documentar aquí.",
  ["Operators"] = "Operadores",
  ["Other"] = "Otros",
  ["Parameter"] = "Parámetro",
  ["Parameters"] = "Parámetros",
  ["Programs"] = "Programas",
  ["Re-exports"] = "Reexportados",
  ["Remove symbols and debug information"] = "Quita símbolos e información de depuración",
  ["Returns"] = "Devuelve",
  ["Returns nil, a message and a code."] = "Devuelve nil, un mensaje y un código.",
  ["Returns nil, a message and a code: {codes}."] = "Devuelve nil, un mensaje y un código: {codes}.",
  ["Run a Lua script, or the project's entry"] = "Ejecuta un script Lua, o la entrada del proyecto",
  ["Run the project's tasks (the [tasks] of Luna.toml)"] = "Ejecuta las tareas del proyecto ([tasks] de Luna.toml)",
  ["Run the tests (@std.test)"] = "Ejecuta las pruebas (@std.test)",
  ["Search"] = "Buscar",
  ["Search names, text or signatures (string -> integer)"] = "Busca nombres, texto o firmas (string -> integer)",
  ["Search the documentation"] = "Buscar en la documentación",
  ["See also: {names}"] = "Ver también: {names}",
  ["Serve editors: LuaLS with luna's lints and style"] = "Servir a editores: LuaLS con los lints y el estilo de luna",
  ["Show the version (also -V, --version)"] = "Muestra la versión (también -V, --version)",
  ["print every field of the build: commit, Lua, LLVM, target"] =
  "muestra todos los campos de la build: commit, Lua, LLVM, target",
  ["Silence one place with a comment: ---@diagnostic disable-next-line: <name>. Levels for the project go in Luna.toml's [lint.levels]."] =
  "Calla un lugar con un comentario: ---@diagnostic disable-next-line: <name>. Los niveles del proyecto van en [lint.levels] de Luna.toml.",
  ["Site"] = "Sitio",
  ["Skip to the content"] = "Ir al contenido",
  ["Switch to the dark theme"] = "Cambiar al tema oscuro",
  ["Switch to the light theme"] = "Cambiar al tema claro",
  ["The drop-in tools also answer to their own name: with a symlink `cc -> luna`, `cc hello.c` is the same as `luna cc hello.c`."] =
  "Las herramientas integradas también responden a su propio nombre: con un enlace `cc -> luna`, `cc hello.c` es lo mismo que `luna cc hello.c`.",
  ["The search needs JavaScript; the index lists every name."] =
  "La búsqueda necesita JavaScript; el índice lista todos los nombres.",
  ["The style is the default of luna (2 spaces, 120 columns, double quotes) with Luna.toml's [fmt] over it: any option of the formatter, by name. See internals/specs/luna-fmt.md."] =
  "El estilo es el de luna (2 espacios, 120 columnas, comillas dobles) con [fmt] de Luna.toml encima: cualquier opción del formateador, por nombre. Ver internals/specs/luna-fmt.md.",
  ["This page is not translated yet."] = "Esta página aún no está traducida.",
  ["Type"] = "Tipo",
  ["Types"] = "Tipos",
  ["Values"] = "Valores",
  ["Without an input file, builds the project (the nearest Luna.toml upwards): entry, output directory, optimization and targets come from its [build] section, and the options override them."] =
  "Sin archivo de entrada, compila el proyecto (el Luna.toml más cercano hacia arriba): entrada, directorio de salida, optimización y targets salen de su sección [build], y las opciones los reemplazan.",
  ["`{name}` ({group}): `luna --explain {code}`"] = "`{name}` ({group}): `luna --explain {code}`",
  ["`{name}` is in the Topics of {module}, which has no such item"] =
  "`{name}` está en los Topics de {module}, que no tiene ese elemento",
  ["`{name}` is private: the docs of a public item link to it, and it has no page"] =
  "`{name}` es privado: la documentación de un elemento público lo enlaza y no tiene página",
  ["`{name}` names nothing that the docs of the project or of @std know"] =
  "`{name}` no nombra nada que conozca la documentación del proyecto o de @std",
  ["a file, in the terminal (in a project or not)"] = "un archivo, en la terminal (en un proyecto o no)",
  ["a message has a bad Content-Length: {value}"] = "un mensaje tiene un Content-Length inválido: {value}",
  ["a message has no Content-Length header"] = "un mensaje no tiene cabecera Content-Length",
  ["a message's header is too long"] = "la cabecera de un mensaje es muy larga",
  ["a name (greet.hello, User:greeting, @std.fs.read), @std (its modules), or Lua files"] =
  "un nombre (greet.hello, User:greeting, @std.fs.read), @std (sus módulos) o archivos Lua",
  ["a name of @std"] = "un nombre de @std",
  ["a project in ./hello"] = "un proyecto en ./hello",
  ["a script and its arguments"] = "un script y sus argumentos",
  ["a small binary of app.lua"] = "un binario pequeño de app.lua",
  ["a task, after its depends"] = "una tarea, tras sus depends",
  ["a task, with arguments for it"] = "una tarea, con argumentos para ella",
  ["alias"] = "alias",
  ["allow (silence) a lint, a code or a group"] = "permite (calla) un lint, un código o un grupo",
  ["also what is private (_name, ---@private, ---@package)"] = "también lo privado (_nombre, ---@private, ---@package)",
  ["apply the fixes lints mark safe, then report what is left"] =
  "aplica los arreglos seguros, luego informa lo que queda",
  ["arguments after -- need exactly one task name"] = "los argumentos tras -- necesitan un solo nombre de tarea",
  ["cannot read {path}"] = "no se lee {path}",
  ["class"] = "clase",
  ["code {code}"] = "código {code}",
  ["colors even without a terminal (0-3: none, 16, 256, truecolor)"] =
  "colores aun sin terminal (0-3: ninguno, 16, 256, truecolor)",
  ["compiling {what} failed: {file} (see the error above)"] =
  "falló la compilación de {what}: {file} (ver el error arriba)",
  ["copy as Markdown"] = "copiar como Markdown",
  ["copy the link"] = "copiar enlace",
  ["created project {name} in the current directory"] = "proyecto {name} creado en el directorio actual",
  ["created project {name} in {path}"] = "proyecto {name} creado en {path}",
  ["dependency cycle: {path}"] = "ciclo en depends: {path}",
  ["do not ask the linter about the failures"] = "no consultar al linter sobre los fallos",
  ["do not create a git repository"] = "no crear un repositorio git",
  ["do not lint the program before compiling it"] = "no revisar el programa antes de compilarlo",
  ["docs from {type}"] = "docs de {type}",
  ["documented"] = "documentado",
  ["does not exist: {path}"] = "no existe: {path}",
  ["embedded: {files}, {size}"] = "embebidos: {files}, {size}",
  ["enum"] = "enum",
  ["exited with code {code}"] = "salió con código {code}",
  ["exited with {how}"] = "salió con {how}",
  ["exited without reporting ({how})"] = "salió sin informar ({how})",
  ["expected an error ({text}), but there was none"] = "se esperaba un error ({text}), no hubo ninguno",
  ["expected an error with {text}, got {got}"] = "se esperaba un error con {text}, llegó {got}",
  ["explain an error, warning or lint code (E0101, L2050)"] = "explica un código de error, aviso o lint (E0101, L2050)",
  ["failures:"] = "fallos:",
  ["field"] = "campo",
  ["files and directories (default: the project)"] = "archivos y directorios (por defecto: el proyecto)",
  ["files and directories (default: the project); - formats stdin to stdout"] =
  "archivos y directorios (por defecto: el proyecto); - formatea stdin a stdout",
  ["files in parallel (default: [test] jobs, or the cores)"] =
  "archivos en paralelo (defecto: jobs de [test], o núcleos)",
  ["fix what can be fixed safely"] = "corrige lo que es seguro",
  ["for CI: exit 1 when a file is not formatted"] = "para CI: sale con 1 si un archivo no está formateado",
  ["found by the linter: {code} {name}: {message}"] = "lo encontró el linter: {code} {name}: {message}",
  ["from {type}"] = "de {type}",
  ["function"] = "función",
  ["guide"] = "guía",
  ["has nothing to run: set script, luna or depends"] = "no ejecuta nada: indica script, luna o depends",
  ["how much of the public API has docs and examples, per module"] =
  "cuánto de la API pública tiene documentación y ejemplos, por módulo",
  ["invalid define '{define}'"] = "define no válido '{define}'",
  ["invalid package name {name}: it must match [a-z][a-z0-9_-]* (at most 64 characters)"] =
  "nombre de paquete no válido {name}: debe cumplir [a-z][a-z0-9_-]* (como máximo 64 caracteres)",
  ["invalid pattern {pattern}"] = "patrón no válido {pattern}",
  ["invalid target: {target}"] = "target no válido: {target}",
  ["its Lua bytecode format ({bits} bits, {endian}-endian) differs from the host's; target not supported yet"] =
  "su formato de bytecode Lua ({bits} bits, {endian}-endian) difiere del host; target aún no soportado",
  ["keep running: after the first run, re-run the test files that load a changed file (and new test files)"] =
  "seguir: tras la primera vez, repite los archivos de prueba que cargan un archivo cambiado (y nuevos)",
  ["kill a file after this many seconds, 0 = never (default: [test] timeout, or 60)"] =
  "mata un archivo tras estos segundos, 0 = nunca (por defecto: timeout de [test], o 60)",
  ["killed by signal {signal}"] = "matado por señal {signal}",
  ["link failed (see the error above)"] = "falló el enlazado (ver el error arriba)",
  ["linking {what} failed (see the error above)"] = "falló el enlazado de {what} (ver el error arriba)",
  ["list every lint: code, name, group, default level"] = "lista cada lint: código, nombre, grupo, nivel",
  ["luna doc @std answers in the terminal and writes no site; for luna's documentation as a site, run luna --tour"] =
  "luna doc @std responde en la terminal y no escribe ningún sitio; para la documentación de luna como sitio, usa luna --tour",
  ["luna doc needs a project here (a Luna.toml here or above); files and @std work anywhere"] =
  "luna doc necesita un proyecto aquí (un Luna.toml aquí o encima); archivos y @std funcionan en cualquier lugar",
  ["luna doc serves localhost only"] = "luna doc solo sirve a localhost",
  ["luna doc takes Lua files, or one name; not both, nor several names"] =
  "luna doc toma archivos Lua, o un nombre; no ambos, ni varios nombres",
  ["luna doc: serving the site at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna doc: sirviendo el sitio en http://localhost:{port}/ (Ctrl-C lo detiene)",
  ["luna doc: {count} annotation(s) written in {files} file(s); {left} left (no type LuaLS infers)"] =
  "luna doc: {count} anotación(es) escrita(s) en {files} archivo(s); quedan {left} (sin tipo que LuaLS infiera)",
  ["luna doc: {count} example value(s) rewritten"] = "luna doc: {count} valor(es) de ejemplo reescritos",
  ["luna doc: {count} file(s) in {dir}"] = "luna doc: {count} archivo(s) en {dir}",
  ["luna doc: {count} page(s) in {dir}"] = "luna doc: {count} página(s) en {dir}",
  ["luna fmt would change this file from this line on"] = "luna fmt cambiaría este archivo desde esta línea",
  ["luna fmt: {changed} of {total} file(s) formatted"] = "luna fmt: {changed} de {total} archivo(s) formateado(s)",
  ["luna fmt: {changed} of {total} file(s) would change"] = "luna fmt: {changed} de {total} archivo(s) cambiaría(n)",
  ["luna lint: fixed {count} problem(s) in {files} file(s)"] = "luna lint: {count} arreglo(s) en {files} archivo(s)",
  ["luna lint: {errors} error(s), {warnings} warning(s) in {files} file(s)"] =
  "luna lint: {errors} error(es), {warnings} aviso(s) en {files} archivo(s)",
  ["luna lsp: LuaLS stopped; restart the language server"] =
  "luna lsp: LuaLS se detuvo; reinicia el servidor de lenguaje",
  ["luna lsp: Luna.toml: {message} ({code})"] = "luna lsp: Luna.toml: {message} ({code})",
  ["luna's documentation is not installed in {dir}; run xmake to build it"] =
  "la documentación de luna no está instalada en {dir}; ejecuta xmake para construirla",
  ["luna's language: en, es, pt, fr, it, ro, ca (default: LANG)"] =
  "idioma de luna: en, es, pt, fr, it, ro, ca (por defecto: LANG)",
  ["luna: apply the fix of {name} ({code})"] = "luna: aplicar el arreglo de {name} ({code})",
  ["luna: the tour of luna's documentation is at http://localhost:{port}/ (Ctrl-C stops it)"] =
  "luna: el recorrido por la documentación de luna está en http://localhost:{port}/ (Ctrl-C lo detiene)",
  ["make a lint, a code or a group an error (-D warnings: every warning)"] =
  "vuelve error un lint, código o grupo (-D warnings: todo aviso)",
  ["md (one file per module and type) or json (the model)"] = "md (un archivo por módulo y tipo) o json (el modelo)",
  ["method"] = "método",
  ["module"] = "módulo",
  ["module not found: {name}"] = "módulo no encontrado: {name}",
  ["must be MAJOR.MINOR.PATCH (e.g. 0.1.0)"] = "debe ser MAJOR.MINOR.PATCH (p. ej. 0.1.0)",
  ["must be a colour as #rrggbb"] = "debe ser un color #rrggbb",
  ["must be a non-empty array of strings"] = "debe ser una lista de textos no vacía",
  ["must be a relative path inside the project, without . or .. components"] =
  "debe ser una ruta relativa dentro del proyecto, sin componentes . ni ..",
  ["must be a string"] = "debe ser un texto",
  ["must be a table"] = "debe ser una tabla",
  ["must be a table of strings"] = "debe ser una tabla de textos",
  ["must be a whole number of seconds, 0 or more"] = "debe ser un número entero de segundos, 0 o más",
  ["must be a whole number, 0 or more"] = "debe ser un número entero, 0 o más",
  ["must be an array of strings"] = "debe ser un array de textos",
  ["must be luna or system"] = "debe ser luna o system",
  ["must be one of en, es, pt, fr, it, ro, ca"] = "debe ser en, es, pt, fr, it, ro o ca",
  ["must be speed, size or debug"] = "debe ser speed, size o debug",
  ["must match [a-z0-9][a-z0-9_:-]* (at most 64 characters)"] = "debe cumplir [a-z0-9][a-z0-9_:-]* (hasta 64 caracteres)",
  ["must match [a-z][a-z0-9_-]* (at most 64 characters)"] = "debe cumplir [a-z][a-z0-9_-]* (máximo 64 caracteres)",
  ["native module not installed: @std.{name} (missing {path})"] =
  "módulo nativo no instalado: @std.{name} (falta {path})",
  ["next steps:"] = "y después:",
  ["no Luna.toml here or above: without paths, luna fmt works on a project\nname what to format (luna fmt src/ file.lua) or use - for stdin"] =
  "no hay Luna.toml aquí ni arriba: sin rutas, luna fmt trabaja sobre un proyecto\nindica qué formatear (luna fmt src/ archivo.lua) o usa - para stdin",
  ["no Luna.toml here or above: without paths, luna lint works on a project\nname what to check (luna lint src/ file.lua)"] =
  "no hay Luna.toml aquí ni arriba: sin rutas, luna lint trabaja sobre un proyecto\nindica qué revisar (luna lint src/ archivo.lua)",
  ["no Luna.toml in this directory or above: run `luna task` inside a project (luna init creates one)"] =
  "no hay Luna.toml aquí ni encima: ejecuta `luna task` dentro de un proyecto (luna init crea uno)",
  ["no benchmarks found"] = "ningún benchmark",
  ["no build report"] = "sin informe",
  ["no free port from {port} to the 20 ports after it"] = "ningún puerto libre de {port} a los 20 siguientes",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna build app.lua) or create a project (luna init)"] =
  "no hay archivo de entrada ni Luna.toml en este directorio ni arriba: pasa un archivo (luna build app.lua) o crea un proyecto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run --watch app.lua) or create a project (luna init)"] =
  "no hay script ni Luna.toml en este directorio ni arriba: pasa un archivo (luna run --watch app.lua) o crea un proyecto (luna init)",
  ["no script and no Luna.toml in this directory or above: pass a file (luna run app.lua) or create a project (luna init)"] =
  "no hay script ni Luna.toml en este directorio ni arriba: pasa un archivo (luna run app.lua) o crea un proyecto (luna init)",
  ["no such directory: {path}"] = "falta el directorio: {path}",
  ["no such lint or group: {name}{hint}"] = "no existe ese lint o grupo: {name}{hint}",
  ["no such source: {path}"] = "falta la fuente: {path}",
  ["no task named {name}"] = "no hay tarea {name}",
  ["no tasks: add a [tasks.<name>] table to Luna.toml"] = "sin tareas: agrega una tabla [tasks.<nombre>] a Luna.toml",
  ["no tests found"] = "ninguna prueba",
  ["non-static require: the module must be included with a literal require or it will fail at runtime"] =
  "require no estático: el módulo debe incluirse con un require literal o fallará al ejecutarse",
  ["not empty: no colors (no-color.org)"] = "no vacía: sin colores (no-color.org)",
  ["nothing is documented as {name}{hint}"] = "nada está documentado como {name}{hint}",
  ["nothing to run"] = "nada que ejecutar",
  ["nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)"] =
  "no hay dónde poner la caché: define LUNA_CACHE_DIR (o HOME)",
  ["one function, in the terminal"] = "una función, en la terminal",
  ["only musl is supported on linux"] = "en linux solo se soporta musl",
  ["only gnu (mingw-w64) is supported on windows"] = "en windows solo se soporta gnu (mingw-w64)",
  ["@std.{module} cannot be used on {system} yet: {reason}"] = "@std.{module} aún no se puede usar en {system}: {reason}",
  ["only some tests"] = "algunas pruebas",
  ["operating system not supported yet"] = "sistema operativo aún no soportado",
  ["os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arch or triple; can be repeated; default: the host"] =
  "os/arch (linux/amd64, linux/arm64, linux/rv64, windows/amd64, macos/arm64, macos/amd64), arquitectura o triple; repetible; por defecto: el host",
  ["output binary (default: dist/<name> in a project, the input without .lua in the current directory otherwise); one target only"] =
  "binario de salida (por defecto: dist/<name> en un proyecto, si no la entrada sin .lua en el directorio actual); un solo target",
  ["package name (default: the directory's name)"] = "nombre del paquete (por defecto: el del directorio)",
  ["path leaves the module: {path}"] = "la ruta sale del módulo: {path}",
  ["pattern {pattern} matches {n} files"] = "patrón {pattern}: {n} archivos",
  ["pretty (default), short (one line each) or json (one object each)"] =
  "pretty (por defecto), short (una línea) o json (un objeto)",
  ["print a primer for AI agents: how to use luna and read its docs"] =
  "imprime una guía para agentes de IA: cómo usar luna y leer sus docs",
  ["print the tasks in the order they would run, and run none"] =
  "muestra las tareas en el orden en que correrían, sin ejecutar ninguna",
  ["printed {got}, expected {expected}"] = "imprimió {got}, se esperaba {expected}",
  ["private"] = "privado",
  ["program"] = "programa",
  ["required table"] = "tabla obligatoria",
  ["restart it when a file it loaded (or Luna.toml) changes"] =
  "lo reinicia si cambia un archivo cargado (o Luna.toml)",
  ["restarting: {what}"] = "reiniciando: {what}",
  ["rewrite nothing: list the files that would change, exit 1 if any"] =
  "no reescribe nada: lista lo que cambiaría, sale con 1 si hay algo",
  ["rewrite the snapshots (test.snapshot) that differ"] = "reescribe las snapshots (test.snapshot) que difieren",
  ["run only the tests whose full name (\"group > test\") matches the Lua pattern"] =
  "solo las pruebas cuyo nombre completo (\"grupo > prueba\") cumple el patrón Lua",
  ["run the benchmarks (*_bench.lua, bench_*.lua; @std.bench) instead of the tests, one file at a time"] =
  "ejecuta los benchmarks (*_bench.lua, bench_*.lua; @std.bench) en vez de las pruebas, un archivo a la vez",
  ["run the examples and write the values the code gives after their -->"] =
  "ejecuta los ejemplos y escribe tras su --> los valores que da el código",
  ["run the examples of the docs (doctests); write nothing"] =
  "ejecuta los ejemplos de la documentación (doctests); no escribe nada",
  ["run the examples of the docs, as luna test does"] = "ejecuta los ejemplos de la documentación, como luna test",
  ["runtime sources missing in {path}"] = "faltan las fuentes del runtime en {path}",
  ["script and luna cannot both be set"] = "script y luna no pueden ir juntos",
  ["searched in:"] = "buscado en:",
  ["serve luna's documentation on localhost: its guides and @std's reference"] =
  "sirve la documentación de luna en localhost: sus guías y la referencia de @std",
  ["serve the site on localhost, rebuilt and reloaded on every change"] =
  "sirve el sitio en localhost, reconstruido y recargado en cada cambio",
  ["show each step and each compiler command"] = "muestra cada paso y cada comando del compilador",
  ["signal {signal}"] = "señal {signal}",
  ["since {version}"] = "desde {version}",
  ["source"] = "fuente",
  ["src/, every warning an error (for CI)"] = "src/, todo aviso como error (para CI)",
  ["started by the editor, which talks to it over stdin and stdout"] =
  "lo inicia el editor, que le habla por stdin y stdout",
  ["talk over stdin and stdout (the default; editors' clients add it)"] =
  "hablar por stdin y stdout (por defecto; los editores lo añaden)",
  ["target not installed: {triple} (missing {path})"] = "target no instalado: {triple} (falta {path})",
  ["task {name} failed: {how}"] = "la tarea {name} falló: {how}",
  ["task {name}: the script {path} does not exist"] = "tarea {name}: el script {path} no existe",
  ["test files and directories (default: the project's [test] paths, or .)"] =
  "archivos y directorios de pruebas (por defecto: paths de [test], o .)",
  ["the background's color, when the terminal does not tell it"] = "el color del fondo, cuando la terminal no lo dice",
  ["the cache's base without LUNA_CACHE_DIR (default: ~/.cache)"] =
  "la base de la caché sin LUNA_CACHE_DIR (por defecto: ~/.cache)",
  ["the directory name {name} is not a valid package name ([a-z][a-z0-9_-]*, at most 64 characters): use --name <name>"] =
  "el nombre del directorio {name} no es un nombre de paquete válido ([a-z][a-z0-9_-]*, máximo 64 caracteres): usa --name <name>",
  ["the document changed while it was formatted"] = "el documento cambió mientras se formateaba",
  ["the example should have raised an error, and it did not"] = "el ejemplo debía lanzar un error y no lo hizo",
  ["the file is read-only"] = "archivo de solo lectura",
  ["the files have no directory in common besides /"] = "los archivos no comparten más directorio que /",
  ["the modules of @std, in the terminal"] = "los módulos de @std, en la terminal",
  ["the output would overwrite the input ({path}); choose another one with -o"] =
  "la salida sobrescribiría la entrada ({path}); elige otra con -o",
  ["the program's entry (default: the project's)"] = "la entrada del programa (por defecto: la del proyecto)",
  ["the project's entry, restarted on changes"] = "la entrada del proyecto, reiniciada al cambiar",
  ["a program on standard input, as luna -"] = "un programa en la entrada estándar, como luna -",
  ["the project's site, in [doc] output (dist/doc)"] = "el sitio del proyecto, en [doc] output (dist/doc)",
  ["the project, for two targets"] = "el proyecto, para dos targets",
  ["the runtime"] = "el runtime",
  ["the script, or - for a program on standard input (default: the project's entry)"] =
  "el script, o - para un programa en la entrada estándar (por defecto: la entrada del proyecto)",
  ["the script's arguments (in `arg` and `...`)"] = "los argumentos del script (en `arg` y `...`)",
  ["the share of documented items, per module"] = "la parte de elementos documentados, por módulo",
  ["the site has no page at {path}"] = "el sitio no tiene página en {path}",
  ["the system's language, unless LC_ALL or LC_MESSAGES are set"] =
  "el idioma del sistema, salvo que haya LC_ALL o LC_MESSAGES",
  ["the tasks to run (default: list them)"] = "las tareas a ejecutar (por defecto: listarlas)",
  ["the terminal's kind: *-256color gives 256 colors, dumb none"] =
  "el tipo de terminal: *-256color da 256 colores, dumb ninguno",
  ["the value is {got}, and the example expects {expected}"] = "el valor es {got} y el ejemplo espera {expected}",
  ["the whole project"] = "todo el proyecto",
  ["the width of the help when it is not a terminal"] = "el ancho de la ayuda cuando no es una terminal",
  ["these files already exist, nothing was written:"] = "estos archivos ya existen, no se escribió nada:",
  ["timed out after {seconds} s"] = "tiempo agotado: {seconds} s",
  ["total"] = "total",
  ["truecolor or 24bit: 16 million colors"] = "truecolor o 24bit: 16 millones de colores",
  ["unknown @std module: {name}"] = "módulo @std desconocido: {name}",
  ["unknown architecture: {name}"] = "arquitectura desconocida: {name}",
  ["unknown code {code}{hint}"] = "código inválido {code}{hint}",
  ["unknown directive '{name}'"] = "directiva desconocida '{name}'",
  ["unknown flag {flag}"] = "opción no válida {flag}",
  ["unknown key"] = "clave inválida",
  ["unknown operating system: {name}"] = "sistema operativo desconocido: {name}",
  ["unknown table"] = "tabla no válida",
  ["unsupported character in the path"] = "carácter no soportado en la ruta",
  ["value"] = "valor",
  ["warn for a lint, a code or a group"] = "avisa por un lint, un código o un grupo",
  ["watching {n} file"] = { one = "vigilando {n} archivo", other = "vigilando {n} archivos" },
  ["what to optimize for (default: speed)"] = "qué optimizar (por defecto: speed)",
  ["when the program fails, do not ask the linter about the error"] =
  "si el programa falla, no consultar al linter sobre el error",
  ["where (default: the current directory; created if missing)"] =
  "dónde (por defecto: el directorio actual; se crea si falta)",
  ["where --format writes (a directory; - is stdout)"] = "dónde escribe --format (un directorio; - es stdout)",
  ["where luna build keeps the compiled runtime and @std objects"] =
  "dónde guarda luna build el runtime y los objetos de @std",
  ["where the compiled runtime and @std objects are kept"] =
  "dónde se guardan el runtime compilado y los objetos de @std",
  ["with --serve, the first port tried (default 4242)"] = "con --serve, el primer puerto probado (por defecto 4242)",
  ["with --watch, clear the screen before each run"] = "con --watch, limpia la pantalla antes de cada ejecución",
  ["with examples"] = "con ejemplos",
  ["write the ---@param and ---@return types LuaLS infers (the paths: files or directories)"] =
  "escribe los tipos ---@param y ---@return que LuaLS infiere (las rutas: archivos o directorios)",
  ["write the docs with the site open in a browser: it reloads on save"] =
  "escribe la documentación con el sitio abierto en un navegador: recarga al guardar",
  ["write the types LuaLS infers into src/"] = "escribe en src/ los tipos que LuaLS infiere",
  ["{count} lint error(s) in the program: fix them, or build with --no-lint"] =
  "{count} error(es) de lint en el programa: corrígelos, o usa --no-lint",
  ["{count} lint warning(s) in the program: `luna lint` shows them"] =
  "{count} aviso(s) de lint en el programa: `luna lint` los muestra",
  ["{file}: a translation without its original ({original} does not exist)"] =
  "{file}: una traducción sin su original ({original} no existe)",
  ["{file}: written in the site's language ({language}); the original is {original}"] =
  "{file}: escrito en el idioma del sitio ({language}); el original es {original}",
  ["{key}: must be a URL (https://…)"] = "{key}: debe ser una URL (https://…)",
  ["{key}: must be a whole number from 1 to 10000"] = "{key}: debe ser un entero de 1 a 10000",
  ["{key}: must be allow, warn or deny"] = "{key}: debe ser allow, warn o deny",
  ["{key}: must be keep or a whole number of spaces up to 10000"] =
  "{key}: debe ser keep o un número de espacios hasta 10000",
  ["{key}: must be keep, fixed(N), min(N) or max(N), N up to 10000"] =
  "{key}: debe ser keep, fixed(N), min(N) o max(N), N hasta 10000",
  ["{key}: must be one of {values}"] = "{key}: debe ser uno de {values}",
  ["{key}: must be true or false"] = "{key}: debe ser true o false",
  ["{key}: no such lint or group"] = "{key}: no existe ese lint o grupo",
  ["{name} is an internal luna module"] = "{name} es un módulo interno de luna",
  ["{name} is internal to @std.{owner}"] = "{name} es interno de @std.{owner}",
  ["{name} is not a task"] = "{name} no es una tarea",
  ["{name} only exists inside luna (luna run); it cannot go into a binary"] =
  "{name} solo existe dentro de luna (luna run); no puede ir en un binario",
  ["{n} benchmark(s) in {files} file(s), {failed} failed ({seconds} s)"] =
  "{n} benchmark(s) en {files} archivo(s), {failed} fallidos ({seconds} s)",
  ["{n} file"] = { one = "{n} arch.", other = "{n} arch." },
  ["{n} file changed"] = { one = "{n} archivo cambió", other = "{n} archivos camb." },
  ["{n} module"] = { one = "{n} módulo", other = "{n} módulos" },
  ["{n} test file"] = { one = "{n} arch. prueba", other = "{n} arch. prueba" },
  ["{n} test(s) in {files} file(s): {passed} passed, {failed} failed{others} ({seconds} s)"] =
  "{n} prueba(s) en {files} archivo(s): {passed} bien, {failed} mal{others} ({seconds} s)",
  ["{path} changed"] = "{path} cambió",
  ["{path} changed while luna formatted it: left as it is"] =
  "{path} cambió mientras luna lo formateaba: queda como está",
  ["{path} created"] = "{path} creado",
  ["{path} is already a project (it has a {file})"] = "{path} ya es un proyecto (tiene un {file})",
  ["{path} is already inside the project at {project}"] = "{path} ya está dentro del proyecto en {project}",
  ["{path} is not a file or a directory"] = "{path} no es un archivo ni un directorio",
  ["{path} is not luna's and says another style for: {keys}"] = "{path} no es de luna y pide otro estilo para: {keys}",
  ["{path} is not under {root}, the project of the first file"] =
  "{path} no está bajo {root}, el proyecto del primer archivo",
  ["{path} leads out of the site's directory"] = "{path} sale del directorio del sitio",
  ["{path} removed"] = "{path} borrado",
  ["{path}: does not parse: left as it is"] = "{path}: no se puede leer: queda como está",
  ["{path}: formatted, it would not compile or would do something else: left as it is"] =
  "{path}: formateado, no compilaría o haría otra cosa: queda como está",
  ["{path}: formatting it again kept changing it: left as it is"] =
  "{path}: formatearlo otra vez lo seguía cambiando: queda como está",
  ["{path}: no such Lua file"] = "{path}: archivo Lua no existe",
  ["{path}: not a directory"] = "{path}: no es un directorio",
  ["{path}: nothing to document (a module is what its file returns)"] =
  "{path}: nada que documentar (un módulo es lo que su archivo devuelve)",
  ["{tool} is run by the backend, before the command line"] =
  "{tool} lo ejecuta el backend, antes de la línea de comandos",
  ["task {name} is already running: {path}"] = "la tarea {name} ya se está ejecutando: {path}",
  ["arguments after -- need a task that runs something, not a group"] =
  "los argumentos tras -- necesitan una tarea que ejecute algo, no un grupo",
  ["must be one line without control characters"] = "debe ser una sola línea sin caracteres de control",
  ["names and values cannot contain a NUL character"] = "nombres y valores no pueden llevar un carácter NUL",
  ["a file path has no empty, . or .. part"] = "una ruta no tiene partes vacías, . ni ..",
  ["a file path is relative, as data/table.txt"] = "una ruta de archivo es relativa, como data/table.txt",
  ["a module name is dotted identifiers, as tools.names"] =
  "un nombre de módulo: identificadores con puntos, tools.names",
  ["env needs a variable name, as env:HOME"] = "env pide un nombre de variable, como env:HOME",
  ["exit code {code}"] = "salida {code}",
  ["must be a string or false"] = "debe ser un texto o false",
  ["net takes no value"] = "net no lleva valor",
  ["not a permission: use net, run:<name>, env:<NAME> or read:<path>"] =
  "no es un permiso: usa net, run:<nombre>, env:<NOMBRE> o read:<ruta>",
  ["read needs an absolute path, as read:/opt/sdk"] = "read necesita una ruta absoluta, como read:/opt/sdk",
  ["run needs a program name, as run:docker"] = "run pide un nombre de programa, como run:docker",
  ["the build script {path} does not exist"] = "el script de build {path} no existe",
  ["the content of a file is a string"] = "el contenido de un archivo es un texto",
  ["the module {name} is generated twice"] = "el módulo {name} se genera dos veces",
  ["the names luna and std are luna's"] = "los nombres luna y std son de luna",
  ["the source of a module is a string"] = "el código de un módulo es un texto",
  ["{script} ended before it finished ({how})"] = "{script} terminó antes de acabar ({how})",
  ["@build/ needs a build script that generates files (build.lua)"] =
  "@build/ necesita un script de build que genere archivos (build.lua)",
  ["patterns of @build/ and of the sources cannot be mixed in one call"] =
  "patrones de @build/ y de las fuentes no se mezclan en una llamada",
  ["the module {name} is generated by build.lua and is also a source file: {path}"] =
  "el módulo {name} lo genera build.lua y también es un archivo fuente: {path}",
  ["an environment variable's name is a string"] = "el nombre de una variable de entorno es un texto",
  ["an input is the path of a file"] = "una entrada es la ruta de un archivo",
  ["{name} is not available in build.lua, which runs in a sandbox"] =
  "{name} no está disponible en build.lua, que corre en un sandbox",
  ["use build.env(name)"] = "usa build.env(nombre)",
  ["bytecode cannot be loaded in build.lua"] = "build.lua no puede cargar bytecode",
  ["writing {path} is not allowed: build.lua writes only under build.out, {out} (E1103)"] =
  "no se permite escribir {path}: build.lua solo escribe en build.out, {out} (E1103)",
  ["let build.lua download (build.fetch)"] = "deja que build.lua descargue (build.fetch)",
  ["programs build.lua may run; bare: any"] = "programas permitidos; sin valor: todos",
  ["variables build.lua may read; bare: any"] = "variables permitidas; sin valor: todas",
  ["paths build.lua may read; bare: any"] = "rutas permitidas; sin valor: todas",
  ["give build.lua every permission"] = "da a build.lua todos los permisos",
  ["never ask for a permission: refuse it"] = "no pide permisos: los rechaza",
  ["{script} requests {kind} access to \"{target}\"."] = "{script} pide acceso de {kind} a \"{target}\".",
  ["{script} requests {kind} access."] = "{script} pide acceso de {kind}.",
  ["Requested by `{api}` at {where}."] = "Pedido por `{api}` en {where}.",
  ["Learn more at: luna --explain E1102"] = "Más información: luna --explain E1102",
  ["Run again with {flag} to bypass this prompt."] = "Ejecuta de nuevo con {flag} para evitar esta pregunta.",
  ["Allow? [y/n/A] (y = yes, allow; n = no, deny; A = allow all {kind} permissions) > "] =
  "¿Permitir? [y/n/A] (y = sí; n = no, denegar; A = permitir todos los permisos de {kind}) > ",
  ["Unrecognized answer: type y, n or A."] = "Respuesta no válida: escribe y, n o A.",
  ["{api} needs {kind} access{target} (E1102): pass {flag}, or add \"{entry}\" to allow in [build] of Luna.toml"] =
  "{api} necesita acceso de {kind}{target} (E1102): pasa {flag}, o añade \"{entry}\" a allow en [build] de Luna.toml",
  [" to {target}"] = " a {target}",
  ["archiving {what} failed (see the error above)"] = "falló el archivado de {what} (ver el error arriba)",
  ["build.cc needs a table, as { sources = { \"c/a.c\" } }"] =
  "build.cc necesita una tabla, como { sources = { \"c/a.c\" } }",
  ["build.cc: std is a name, as c11 or c++20"] = "build.cc: std es un nombre, como c11 o c++20",
  ["build.executable needs a table, as { name = \"tool\", objects = objects }"] =
  "build.executable necesita una tabla, como { name = \"tool\", objects = objects }",
  ["the module name {name} is used twice in build.lua"] = "el nombre de módulo {name} se usa dos veces en build.lua",
  ["the native module {name} of build.lua cannot be loaded here (E1108): benchmarks and doctests cannot load it"] =
  "el módulo nativo {name} de build.lua no se carga aquí (E1108): los benchmarks y los doctests no lo cargan",
  ["{call}: objects is a list of what build.cc or build.archive returned"] =
  "{call}: objects es la lista que devolvió build.cc o build.archive",
  ["{call}: the name is letters, digits, _ . + and -"] = "{call}: el nombre son letras, dígitos, _ . + y -",
  ["{call}: {field} is a list of strings"] = "{call}: {field} es una lista de textos",
  ["build.fetch needs a table, as { url = \"https://…\", sha256 = \"<64 hex digits>\" }"] =
  "build.fetch necesita una tabla, como { url = \"https://…\", sha256 = \"<64 dígitos hex>\" }",
  ["build.fetch takes an http, https or file URL"] = "build.fetch acepta una URL http, https o file",
  ["build.fetch: extract is true, or { strip = n }"] = "build.fetch: extract es true, o { strip = n }",
  ["build.install takes a file of the project, or one the script built or wrote in build.out: {path}"] =
  "build.install toma un archivo del proyecto, o uno que el script hizo o escribió en build.out: {path}",
  ["build.run runs luna, a program this script built, or a program granted by run:<name>"] =
  "build.run ejecuta luna, un programa que el script hizo, o uno permitido por run:<nombre>",
  ["build.run takes its options as a table"] = "build.run toma sus opciones como una tabla",
  ["build.run: cwd is a directory of the project or build.out"] =
  "build.run: cwd es un directorio del proyecto o de build.out",
  ["installed {files} in {dir} ({target}, {mode})"] = "instalado {files} en {dir} ({target}, {mode})",
  ["the file at {url} has the hash {got}, not {want} (E1109)"] =
  "el archivo de {url} tiene el hash {got}, no {want} (E1109)",
  ["this project has no Lua entry ([build] entry = false)"] =
  "este proyecto no tiene entrada Lua ([build] entry = false)",
  ["this project has no Lua entry ([build] entry = false) and no build script"] =
  "este proyecto no tiene entrada Lua ([build] entry = false) ni build script",
  ["{program} is not on PATH"] = "{program} no está en PATH",
  ["@std.build exists only in build.lua"] = "@std.build solo existe en build.lua",
  ["The program runs with your rights, outside the sandbox."] = "El programa corre con tus derechos, fuera del sandbox.",
  ["{call}: the flag {flag} is not allowed (E1103): it could read or write a file"] =
  "{call}: el flag {flag} no se permite (E1103): podría leer o escribir un archivo",
  ["{call}: a library is a name, as m or pthread (E1103)"] =
  "{call}: una biblioteca es un nombre, como m o pthread (E1103)",
  ["{call}: a path is a string with no NUL byte (E1103)"] =
  "{call}: una ruta es una cadena sin bytes NUL (E1103)",
  ["{call}: {path} is a link, and build.lua does not write through links (E1103)"] =
  "{call}: {path} es un enlace, y build.lua no escribe a través de enlaces (E1103)",
  ["{call}: a mode is a string (E1103)"] =
  "{call}: un modo es una cadena (E1103)",
  ["a name has no control characters"] =
  "un nombre no tiene caracteres de control",
  ["the editor's copy of what build.lua made is not written: {path} is a link or not a directory"] =
  "no se escribe la copia del editor de lo que hizo build.lua: {path} es un enlace o no un directorio",
  ["build.install does not write through a link: {path} is one (or not a directory)"] =
  "build.install no escribe a través de un enlace: {path} lo es (o no es un directorio)",
  ["the binary is not written through a link: {path} is one (or not a directory)"] =
  "el binario no se escribe a través de un enlace: {path} es uno (o no es un directorio)",
  ["the module name {name} clashes with {other} in build.lua"] =
  "el nombre de módulo {name} choca con {other} en build.lua",
  ["{call}: a source is a C or C++ file (.c, .cc, .cpp, .cxx), never assembly or a header: {path} (E1103)"] =
  "{call}: una fuente es un archivo C o C++ (.c, .cc, .cpp, .cxx), nunca ensamblador ni una cabecera: {path} (E1103)",
  ["{call}: the code of {path} has {directive}, which reads a file or makes other directives (E1103)"] =
  "{call}: el código de {path} tiene {directive}, que lee un archivo o crea otras directivas (E1103)",
  ["SOURCE_DATE_EPOCH is a whole number of seconds between 0 and {max}, not \"{value}\" (E1113)"] =
  "SOURCE_DATE_EPOCH es un número entero de segundos entre 0 y {max}, no \"{value}\" (E1113)",
  ["a dependency name cannot be empty"] = "el nombre no puede estar vacío",
  ["a table needs exactly one of version and commit"] = "una tabla necesita exactamente una de version y commit",
  ["commit must be 7 to 40 hexadecimal digits"] = "commit debe tener de 7 a 40 dígitos hexadecimales",
  ["must be a version tag such as v1.2.0 (or a table with commit)"] =
  "debe ser una etiqueta de versión como v1.2.0 (o una tabla con commit)",
  ["{name}: a git name is <host>/<owner>/<repository>"] = "{name}: un nombre git es <host>/<dueño>/<repositorio>",
  ["{name}: leave out the .git suffix"] = "{name}: quita el sufijo .git",
  ["{name}: the path must be components of letters, digits, . _ ~ -"] =
  "{name}: la ruta debe ser componentes de letras, dígitos, . _ ~ -",
  ["{name}: write the name without a scheme (github.com/owner/repo)"] =
  "{name}: escribe el nombre sin esquema (github.com/dueño/repo)",
  ["no version of {name} satisfies every requirement:"] = "ninguna versión de {name} cumple todos los requisitos:",
  ["{from} wants {requirement}"] = "{from} pide {requirement}",
  ["none"] = "nada",
  ["{name} has no version for {requirement} (available: {versions})"] =
  "{name} no tiene versión para {requirement} (hay: {versions})",
  ["the requirements of the dependencies keep changing each other's choice"] =
  "los requisitos de las dependencias se cambian la elección unos a otros",
  ["{package} gives the module {module}, a name of @std"] = "{package} da el módulo {module}, un nombre de @std",
  ["the module {module} is given by {first} and by {second}"] = "el módulo {module} lo dan {first} y {second}",
  ["[dependencies] in Luna.toml cannot be edited: {why}"] = "[dependencies] de Luna.toml no se puede editar: {why}",
  ["a git package needs a commit"] = "un paquete git necesita un commit",
  ["invalid name"] = "nombre inválido",
  ["it is written inline or with dotted keys; write a [dependencies] table"] =
  "está escrita en línea o con claves con puntos; escribe una tabla [dependencies]",
  ["line {n} has text after the value"] = "la línea {n} tiene texto tras el valor",
  ["line {n} is not a key and a value"] = "la línea {n} no es una clave y un valor",
  ["line {n}: a value on one line was expected"] = "línea {n}: se esperaba un valor en una línea",
  ["modules must be an array of strings"] = "modules debe ser un array de cadenas",
  ["package must be an array of tables"] = "package debe ser un array de tablas",
  ["requires must be an array of strings"] = "requires debe ser un array de cadenas",
  ["the package appears twice"] = "el paquete aparece dos veces",
  ["the table appears twice"] = "la tabla aparece dos veces",
  ["tree must be h1: and a base64 sha256"] = "tree debe ser h1: y un sha256 en base64",
  ["version must be a string"] = "version debe ser una cadena",
  ["version {version} is not one luna knows (it knows {known})"] =
  "la versión {version} no la conoce luna (conoce {known})",
  ["{file}: {problem}"] = "{file}: {problem}",
  ["{text}: expected <name> <requirement>"] = "{text}: se esperaba <nombre> <requisito>",
  ["the tree in the cache {dir} hashes to {actual}, not {hash}"] =
  "el árbol en la caché {dir} tiene hash {actual}, no {hash}",
  ["{path}: a file name with a newline cannot be in a tree"] = "{path}: un nombre con salto de línea no cabe en un árbol",
  ["{tree} is not in the cache"] = "{tree} no está en la caché",
  ["{url} must be downloaded, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{url} hay que descargarla y --offline (o LUNA_OFFLINE=1) prohíbe la red",
  ["{url}: HTTP {status}"] = "{url}: HTTP {status}",
  ["{url}: only https is allowed"] = "{url}: solo se permite https",
  ["{url}: the archive cannot be extracted: {error}"] = "{url}: no se puede extraer el archivo: {error}",
  ["{url}: too many redirects"] = "{url}: muchas redirecciones",
  ["{url}: {error}"] = "{url}: {error}",
  ["no commit {prefix}: only commits that a tag or a branch points at are found by a short hash; use the full 40 digits"] =
  "no hay commit {prefix}: con un hash corto solo se hallan commits a los que apunta una etiqueta o rama; usa los 40 dígitos",
  ["the commit {prefix} is ambiguous"] = "el commit {prefix} es ambiguo",
  ["{host} is not a host luna can fetch archives from (GitHub, GitLab, Forgejo and Gitea, sourcehut)"] =
  "{host} no es un host del que luna pueda bajar archivos (GitHub, GitLab, Forgejo y Gitea, sourcehut)",
  ["{name} advertises no HEAD"] = "{name} no anuncia HEAD",
  ["{name} has no commit {commit} ({url})"] = "{name} no tiene el commit {commit} ({url})",
  ["{name} {version} ({tree}) is not in the cache, and --offline (or LUNA_OFFLINE=1) forbids the network"] =
  "{name} {version} ({tree}) no está en la caché y --offline (o LUNA_OFFLINE=1) prohíbe la red",
  ["{name} {version}: the files the host serves hash to {actual}, and Luna.lock pins {expected}"] =
  "{name} {version}: los archivos que sirve el host tienen hash {actual} y Luna.lock fija {expected}",
  ["{name}: no such repository ({url})"] = "{name}: no hay repositorio ({url})",
  ["{url}: not a git repository (the answer is not git's smart HTTP protocol)"] =
  "{url}: no es un repositorio git (la respuesta no es el protocolo HTTP inteligente de git)",
  ["a git repository at a commit"] = "un repositorio git en un commit",
  ["never use the network (an error for what must be fetched)"] = "no usa la red (error si algo debe bajarse)",
  ["no Luna.toml in this directory or above: run `luna add` inside a project (luna init creates one)"] =
  "no hay Luna.toml aquí ni encima: ejecuta `luna add` dentro de un proyecto (luna init crea uno)",
  ["note:"] = "nota:",
  ["nothing to change"] = "nada que cambiar",
  ["the latest tag of a git repository"] = "la última etiqueta de un repositorio git",
  ["{name} has no semver tags: pinned to the default branch at {commit}"] =
  "{name} no tiene etiquetas semver: fijado a la rama por defecto en {commit}",
  ["{name} is already a dependency (luna add {name}@latest upgrades it)"] =
  "{name} ya es una dependencia (luna add {name}@latest la actualiza)",
  ["{name} is named twice"] = "{name} aparece dos veces",
  ["{name}: the tree gives other modules than Luna.lock lists ({actual} instead of {expected})"] =
  "{name}: el árbol da otros módulos que los de Luna.lock ({actual} en vez de {expected})",
  ["{name}@ needs a version, a commit or latest"] = "{name}@ necesita una versión, un commit o latest",
  ["{package} already gives the module {module}"] = "{package} ya da el módulo {module}",
  ["{spec} is neither a version tag nor a commit"] = "{spec} no es una etiqueta de versión ni un commit",
  ["not empty or 0: no network, only the cache"] = "no vacío ni 0: sin red, solo la caché",
  ["Luna.lock is not in luna's form"] = "Luna.lock no tiene la forma de luna",
  ["Luna.lock lacks a dependency of Luna.toml: run luna tidy"] =
  "a Luna.lock le falta una dependencia de Luna.toml: ejecuta luna tidy",
  ["Make Luna.toml and Luna.lock true to the code"] = "Ajusta Luna.toml y Luna.lock al código",
  ["add, remove and check what the code needs"] = "añade, quita y revisa lo que el código necesita",
  ["and {n} more"] = "y {n} más",
  ["change nothing: list what would change, and exit 1 if anything would"] =
  "no cambia nada: lista lo que cambiaría y sale con 1 si algo cambiaría",
  ["for CI: change nothing, fail if anything would change"] = "para CI: no cambia nada, falla si algo cambiaría",
  ["luna tidy would change {n} thing(s)"] = "luna tidy cambiaría {n} cosa(s)",
  ["no Luna.toml in this directory or above: run `luna tidy` inside a project (luna init creates one)"] =
  "no hay Luna.toml aquí ni encima: ejecuta `luna tidy` dentro de un proyecto (luna init crea uno)",
  ["nothing requires it"] = "nada lo requiere",
  ["required at {place}"] = "requerido en {place}",
  ["the module {module} is required but no dependency gives it"] =
  "se requiere el módulo {module} pero ninguna dependencia lo da",
  ["{api} needs {kind} access{target} (E1102): pass {flag}"] =
  "{api} necesita acceso {kind}{target} (E1102): pasa {flag}",
  ["the mirror of the dependencies is not written through a link: {path} is one (or not a directory)"] =
  "el espejo de las dependencias no se escribe a través de un enlace: {path} lo es (o no es un directorio)",
  ["another luna (process {pid}) is changing this project's dependencies; waited {seconds} s"] =
  "otro luna (proceso {pid}) está cambiando las dependencias de este proyecto; esperé {seconds} s",
  ["Luna.toml is not valid TOML"] = "Luna.toml no es TOML válido",
  ["the result would not be valid TOML ({why})"] = "el resultado no sería TOML válido ({why})",
  ["the result would not say what was meant (a [dependencies] inside a multi-line string?)"] =
  "el resultado no diría lo que se quería (¿un [dependencies] dentro de un string multilínea?)",
  ["must not contain control characters, quotes or backslashes"] =
  "no puede tener caracteres de control, comillas ni barras invertidas",
  ["{name}: the version, commit or requirement has a character that cannot be written to Luna.toml"] =
  "{name}: la versión, el commit o el requisito tiene un carácter que no se puede escribir en Luna.toml",
  ["the dependencies need more than {max} packages: luna stops resolving them"] =
  "las dependencias necesitan más de {max} paquetes: luna deja de resolverlas",
  ["{n} dependencies look unused, and none is removed: the code requires modules by a name luna cannot read:"] =
  "{n} dependencias parecen sin uso, y no se quita ninguna: el código requiere módulos con un nombre que luna no puede leer:",
  ["kept: {names}"] = "quedan {names}",
  ["{package}'s build.lua generates the module {module}, {why}"] =
  "el build.lua de {package} genera el módulo {module}, {why}",
  ["the project's build.lua"] = "el build.lua del proyecto",
  ["a name that {who} has"] = "un nombre que {who} tiene",
  ["a name of @std, luna or Lua"] = "un nombre de @std, luna o Lua",
  ["which is not under a name the package owns ({names})"] = "que no está bajo un nombre del paquete ({names})",
  ["LUNA_DEPS_TEST_HOSTS: {entry} is not host=<local http base>"] =
  "LUNA_DEPS_TEST_HOSTS: {entry} no es host=<base http local>",
  ["{first} and {second} both generate the file {path}"] = "{first} y {second} generan el mismo archivo {path}",
  ["cannot vouch for the mirror of the dependencies: {error}"] =
  "no se puede avalar el espejo de las dependencias: {error}",
  ["the cache is private to its user: {path} is a link, belongs to somebody else or can be written by everybody; fix its owner and mode, or set LUNA_CACHE_DIR to a directory of your own"] =
  "la caché es privada de su usuario: {path} es un enlace, es de otra persona o cualquiera puede escribir en él; corrige su propietario y modo, o usa LUNA_CACHE_DIR con un directorio tuyo",
  ["commit must be 40 hexadecimal digits"] = "commit debe ser de 40 dígitos hex",
  ["line {n}: {name} is written twice"] = "línea {n}: {name} duplicado",
  ["the dependencies: <host>/<path>, with @version, @commit or @latest"] =
  "las dependencias: <host>/<ruta>, con @versión, @commit o @latest",
  ["{name} is not <host>/<path>, the name of a git repository"] =
  "{name} no es <host>/<ruta>, el nombre de un repositorio git",
  ["a git repository, in the 1.x series"] = "un repositorio git, de la serie 1.x",
  ["name its source: luna add <host>/<path>"] = "indica su fuente: luna add <host>/<ruta>",
  ["Add dependencies: git repositories"] = "Añade dependencias: repositorios git",
  ["Start the REPL: Lua you type, with its results shown"] =
  "Inicia el REPL: Lua que escribes, con sus resultados",
  ["interrupted"] =
  "interrumpido",
  ["cannot write the history: this session's entries are lost ({error})"] =
  "historial no escrito: se pierden las entradas de esta sesión ({error})",
  ["luna {version} · Lua 5.1 · :help for help"] =
  "luna {version} · Lua 5.1 · :help para ayuda",
  ["search"] =
  "busca",
  ["no match"] =
  "ninguna",
  ["{usage} needs an argument"] =
  "{usage} necesita un argumento",
  ["{name} is not loaded"] =
  "{name} no está cargado",
  ["no module is loaded from the project"] =
  "ningún módulo del proyecto está cargado",
  ["reloaded: {names}"] =
  "recargado: {names}",
  ["the native modules of build.lua cannot be required in the REPL ({names}): luna loads no shared object"] =
  "los módulos nativos de build.lua no se pueden requerir en el REPL ({names}): luna no carga objetos compartidos",
  ["no welcome and no goodbye"] =
  "sin bienvenida ni despedida",
  ["(error without a message)"] =
  "(error sin mensaje)",
  ["stop an entry after this many seconds (default: no limit)"] =
  "detiene una entrada tras tantos segundos (por defecto: sin límite)",
  ["July 20, 1969 A.D."] =
  "20 jul. 1969 d. C.",
  ["Here Men from the Planet Earth"] =
  "Aquí hombres del planeta Tierra",
  ["First set Foot upon the Moon"] =
  "pisaron por primera vez la Luna",
  ["We came in Peace for all Mankind"] =
  "Vinimos en paz por toda la humanidad",
  ["luna {version} · Lua 5.1"] =
  "luna {version} · Lua 5.1",
  [":help for help · Ctrl-D to leave"] =
  ":help para ayuda · Ctrl-D para salir",
  ["{years} years ago today"] =
  "hace {years} años, hoy",
  ["Mission complete. Safe travels, astronaut."] =
  "Misión cumplida. Buen viaje, astronauta.",
  ["Houston, we had a problem. Safe travels, astronaut."] =
  "Houston, tuvimos un problema. Buen viaje, astronauta.",
  ["Keys"] =
  "Teclas",
  ["move along the line"] =
  "moverse por la línea",
  ["move by word"] =
  "salta palabras",
  ["cut a word, to the start, to the end"] =
  "corta palabra, al inicio, al final",
  ["paste what was cut"] =
  "pega lo cortado",
  ["add a line"] =
  "añade línea",
  ["complete"] =
  "completa",
  ["history that starts with what is typed"] =
  "historial que empieza por lo escrito",
  ["search the history"] =
  "busca en el historial",
  ["clear the screen"] =
  "limpia la pantalla",
  ["clear the input, stop what runs, or quit on an empty line"] =
  "borra la entrada, detiene lo que corre, o sale en una línea vacía",
  ["quit on an empty line"] =
  "sale con la línea vacía",
  ["Commands"] =
  "Comandos",
  ["this help"] =
  "esta ayuda",
  ["the documentation of a name"] =
  "la documentación de un nombre",
  ["run a file in the session"] =
  "ejecuta un archivo en la sesión",
  ["forget a module, or every project module"] =
  "olvida un módulo, o todos los del proyecto",
  ["a new session"] =
  "una sesión nueva",
  ["quit"] =
  "sale",
  ["a host serves this project already"] =
  "ya hay un host sirviendo este proyecto",
  ["Add luna-side libraries to the bridge's project (luna add)"] =
  "Añade librerías del lado de luna al proyecto del puente (luna add)",
  ["added [bridge] to {path}"] =
  "se añadió [bridge] a {path}",
  ["Build a luna binary that holds only what the bridge uses"] =
  "Compila un binario de luna con solo lo que usa el puente",
  ["built {path} ({count} @std modules)"] =
  "compilado {path} ({count} módulos @std)",
  ["kept {path} as is"] =
  "{path} intacto",
  ["no Luna.toml in this directory or above: run `luna bridge init` first"] =
  "no hay Luna.toml en este directorio ni arriba: ejecuta primero `luna bridge init`",
  ["reload the luna-side modules when they change, and log every call"] =
  "recarga los módulos del lado de luna al cambiar, y registra cada llamada",
  ["run in the background (the log is in the host's directory)"] =
  "se ejecuta en segundo plano (el registro está en el directorio del host)",
  ["Run luna beside an engine that embeds Lua"] =
  "Ejecuta luna junto a un motor que incrusta Lua",
  ["Run the host for the project in the current directory"] =
  "Ejecuta el host del proyecto del directorio actual",
  ["the build for {target} failed"] =
  "falló la compilación para {target}",
  ["the dependencies, as luna add takes them"] =
  "las dependencias, como las toma luna add",
  ["the engine's project (default: the current directory)"] =
  "el proyecto del motor (por defecto: el directorio actual)",
  ["the host did not start: {message} (its log: {log})"] =
  "el host no arrancó: {message} (su registro: {log})",
  ["the SDK, [bridge] and bridge/ in game/"] =
  "el SDK, [bridge] y bridge/ en game/",
  ["the target, repeatable (linux/amd64, linux/arm64, linux/rv64)"] =
  "el destino, repetible (linux/amd64, linux/arm64, linux/rv64)",
  ["Write the SDK into an engine's project"] =
  "Escribe el SDK en el proyecto de un motor",
  ["wrote {path}"] =
  "escrito {path}",
  ["tree (default), grouped, dot, json, svg or treemap (what each module adds)"] =
  "tree (por defecto), grouped, dot, json, svg o treemap (lo que aporta cada módulo)",
  ["for svg: down (default), right or radial"] = "para svg: down (por defecto), right o radial",
  ["for svg: box (default) or dot"] = "para svg: box (por defecto) o dot",
  ["write there (default: standard output)"] = "escribe ahí (por defecto: la salida estándar)",
  ["expand @std: its modules, internal parts and native cores"] =
  "expande @std: sus módulos, partes internas y núcleos nativos",
  ["the packages of Luna.lock, not the modules"] = "los paquetes de Luna.lock, no los módulos",
  ["what each module adds to a binary, and what removing it saves"] =
  "lo que cada módulo añade a un binario, y lo que ahorra quitarlo",
  ["for --sizes: os/arch (default: the host)"] = "para --sizes: os/arch (por defecto: el host)",
  ["for --sizes: what to optimize for (default: speed)"] = "para --sizes: qué optimizar (por defecto: speed)",
  ["only what a module depends on and what uses it"] = "solo de lo que depende un módulo y lo que lo usa",
  ["cut the tree at N levels"] = "corta el árbol en N niveles",
  ["the project's modules as a tree"] = "los módulos del proyecto como árbol",
  ["a picture of the modules"] = "una imagen de los módulos",
  ["The graph comes from the literal requires luna build finds on bytecode; nothing is run."] =
  "El grafo sale de los require literales que luna build halla en el bytecode; no se ejecuta nada.",
  ["{name} is not in the graph of this program (@std's parts are shown with --std)"] =
  "{name} no está en el grafo de este programa (las partes de @std se ven con --std)",
  ["--layout and --style are for --format svg"] = "--layout y --style son para --format svg",
  ["--deps shows the packages: it takes no file, --sizes, --focus, --std or --depth"] =
  "--deps muestra los paquetes: no admite archivo, --sizes, --focus, --std ni --depth",
  ["--deps is shown as tree, dot or json"] = "--deps se muestra como tree, dot o json",
  ["--format {format} writes an image: use -o <file> or redirect the output"] =
  "--format {format} escribe una imagen: usa -o <archivo> o redirige la salida",
  ["--deps needs a project: there is no Luna.toml in this directory or above"] =
  "--deps necesita un proyecto: no hay Luna.toml en este directorio ni encima",
  ["no input file and no Luna.toml in this directory or above: pass a file (luna graph app.lua) or create a project (luna init)"] =
  "ni archivo de entrada ni Luna.toml en este directorio o encima: pasa un archivo (luna graph app.lua) o crea un proyecto (luna init)",
  ["this project has no Lua entry ([build] entry = false): pass a file (luna graph src/app.lua)"] =
  "este proyecto no tiene entrada Lua ([build] entry = false): pasa un archivo (luna graph src/app.lua)",
  ["no dependencies"] = "sin dependencias",
  ["modules"] = "módulos",
  ["cycles"] = "ciclos",
  ["runtime (the Lua VM): {size}"] = "runtime (la VM de Lua): {size}",
  ["modules: {size}"] = "módulos: {size}",
  ["depends on"] = "depende de",
  ["nothing"] = "nada",
  ["project"] = "proyecto",
  ["packages"] = "paquetes",
  ["what each module adds to a binary"] = "lo que cada módulo añade a un binario",
  ["line {n}"] = "línea {n}",
  ["As a tree"] = "Como árbol",
  ["write failed: {error}"] = "no se escribió: {error}",
  ["own size"] = "tamaño",
  ["if removed"] = "al quitar",
  ["The module graph"] = "Grafo de módulos",
  ["non-literal requires"] = "require no literales",
  ["what each module, @std's too, adds to a binary"] = "lo que cada módulo, @std incluido, añade al binario",
  ["Show how a program's modules fit: a tree, an image, DOT or JSON"] =
  "Muestra cómo encajan los módulos: árbol, imagen, DOT o JSON",
  ["used by"] = "usado por",
  ["built {name} in {seconds} s"] = "hecho {name} en {seconds} s",
  ["built {made}"] = "hecho {made}",
  ["in {into}"] = "en {into}",
  ["{n} target"] = { one = "{n} destino", other = "{n} destinos" },
  ["{n} object"] = { one = "{n} objeto", other = "{n} objetos" },
  ["build.summary takes a table with at least made = \"…\""] = "build.summary recibe una tabla con al menos made = \"…\"",
  ["build.summary: message names {name}, which is not a field"] =
  "build.summary: message nombra {name}, que no es un campo",
  ["resolve"] = "resolver",
  ["compile"] = "compilar",
  ["link"] = "enlace",
  ["compile runtime"] = "compilar runtime",
  ["compile {module} ◆"] = "compilar {module} ◆",
  ["build.summary: {field} must not be empty"] = "build.summary: {field} no puede estar vacío",
  ["build.summary: {field} must be a whole number (0 or more)"] =
  "build.summary: {field} debe ser un número entero (0 o más)",
  ["build.summary: {field} must be text"] = "build.summary: {field} debe ser texto",
  ["build.summary: {field} is not a field"] = "build.summary: {field} no es un campo",
  ["build.summary is called once"] = "build.summary: una sola llamada",
  ["generated"] = "generado",
  ["not fetched"] = "no descargado",
  ["some dependencies are not fetched: luna tidy fetches them"] =
  "hay dependencias sin descargar: luna tidy las descarga",
  ["not in Luna.lock"] = "no está en Luna.lock",
  ["{path} is a module of the program: -o would overwrite your source"] =
  "{path} es un módulo del programa: -o sobrescribiría tu código",
  ["-t and -O are for --sizes (and --format treemap)"] = "-t y -O son para --sizes (y --format treemap)",
  ["Luna.toml has [dependencies] but there is no Luna.lock: run luna tidy to resolve and pin them"] =
  "Luna.toml tiene [dependencies] pero no hay Luna.lock: ejecuta luna tidy para resolverlas y fijarlas",
  ["a module name may only hold letters, digits, _, . and -"] =
  "un nombre de módulo solo admite letras, dígitos, _, . y -",
}
