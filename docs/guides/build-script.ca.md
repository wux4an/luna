---
title: Executa codi abans de la compilació
order: 120
---

# Executa codi abans de la compilació

Un projecte pot tenir un `build.lua` a l'arrel. `luna build` l'executa abans de compilar el programa, com Cargo executa `build.rs`. L'script genera mòduls i fitxers Lua, compila C amb el compilador de luna, descarrega fonts, executa eines i diu què enllaçar. Després la compilació continua amb el que l'script ha fet.

L'script fa servir [`@std.build`], que només existeix a `build.lua`. Els exemples de sota es mostren tal com s'escriuen en aquest fitxer, així que els seus blocs no s'executen a les proves.

## Quan s'executa l'script

`luna build`, `luna run` i `luna test` executen primer `build.lua`, en mode projecte. `luna run app.lua` i `luna build app.lua` no l'executen mai, i `luna lint`, `luna doc` i `luna lsp` llegeixen el que va generar l'última execució.

`luna build` executa l'script una vegada per cada objectiu. `luna run` i `luna test` l'executen per a aquesta màquina, en mode `debug`.

L'script s'executa de nou només quan ha canviat alguna cosa que va llegir: un fitxer llegit, els fitxers que inclou una font C, una variable d'entorn, un permís donat o refusat, el mateix `build.lua`, luna, l'objectiu, el mode, `SOURCE_DATE_EPOCH` o `[build]`. Si no, luna reutilitza els resultats. Un fitxer que només llegeix una eina, com un esquema, necessita `build.input("schema.sql")`.

Per fer servir un altre fitxer, o cap, defineix `script` a `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` no executa cap script.

## Genera un mòdul i un fitxer

`build.module` afegeix un mòdul Lua al programa. `build.file` afegeix un fitxer que [`embed.file`] llegeix com `@build/<camí>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

El programa crida `require("version")` i `embed.file("@build/banner.txt")`. Funcionen igual a `luna run`, `luna test` i en un binari compilat. El mòdul no pot tenir el nom d'un mòdul de les teves fonts: això és l'error `E1104`.

`build.target` és per a què serveix el programa, i `build.host` és la màquina que executa la compilació. Per donar forma al programa, fes servir `build.target`.

## Compila C en un mòdul natiu

`build.cc` compila C i C++ amb el compilador de luna, per a l'objectiu o, amb `host = true`, per a aquesta màquina. `build.native` enllaça els objectes al programa com un mòdul:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

El fitxer C exporta `luaopen_fast`, i el programa crida `require("fast")`. Un programa que no requereix el mòdul no el conté. Els objectes es guarden segons el que llegeix el compilador, així que una segona execució no compila res.

El compilador segueix les regles de l'script. Escriu només a la memòria cau de luna, i un fitxer que llegeix (un header, un fitxer d'`#embed`, una font) fora del projecte necessita `read:<ruta>` (`E1102`). `flags` accepta només flags que no poden nomenar un fitxer: avisos (`-W<nom>`), optimització (`-O`), opcions de generació de codi de `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` i `-std`. Qualsevol altre flag (`-o`, `-MF`, `-include`, `-I`, `@fitxer`, `-fproc-stat-report=…`) es rebutja (`E1103`): fes servir `includes`, `defines` i `std`. Una font pot preguntar amb `__has_include` si existeix un fitxer fora del projecte; no n'esbrina res més. Una font és C o C++ (`.c`, `.cc`, `.cpp`, `.cxx`): els fitxers d'ensamblador, i l'ensamblador en línia amb `.incbin`, `.include`, `.macro` o `.rept` (l'assemblador llegeix fitxers que la llista de dependències no mostra), es rebutgen (`E1103`).

luna és un binari estàtic i no carrega objectes compartits, així que un mòdul natiu s'enllaça en un programa. `luna build` l'enllaça. `luna run` compila el projecte per a aquesta màquina en mode `debug` i executa aquest programa. `luna test` fa el mateix amb cada fitxer de prova que requereix un mòdul natiu (directament o a través d'un mòdul de `src/`): compila aquest fitxer en un programa per a aquesta màquina en mode `debug` i l'executa amb el mateix informe, filtre, límit de temps i snapshots. Els fitxers que no en requereixen cap s'executen dins de luna com sempre. Només els benchmarks (`--bench`) i els doctests no poden carregar un mòdul natiu (`E1108`). Els `require` d'un fitxer de test es busquen quan es compila el programa, com els busca `luna build`: un nom escrit com a cadena. Un `package.path` que el fitxer canvia, o un nom que calcula, no es segueix. Aquests programes s'enllacen d'un en un, fins i tot amb `-j`.

## Executa eines i descarrega fonts

`build.run` executa luna mateix, un programa que l'script ha compilat, o un programa de l'amfitrió. Cada un necessita el permís `run`, més avall. No fa servir shell. `build.executable` enllaça una eina, i `inputs` anomena els fitxers que només llegeix l'eina:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` descarrega un fitxer una vegada. Tu dones el SHA-256 del fitxer, i luna el comprova abans que res faci servir els bytes. Un fitxer amb un altre hash atura la compilació (`E1109`). El fitxer es guarda pel seu hash, així que una segona compilació no el descarrega una altra vegada. Un script llegeix només el que ha descarregat, no el que han descarregat altres projectes:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Dona permisos

L'script corre en un sandbox. El seu codi llegeix els fitxers del projecte i els de la instal·lació de luna que llegeix un compilador (els seus headers i els del runtime), i escriu només a `build.out`; luna escriu el que l'script demana (`build.module`, `build.file`, `build.install`) i la còpia de l'editor, mai a través d'un enllaç. Tota la resta és un permís, com a Deno:

| Permís | Permet | Opció |
|---|---|---|
| `net` | `build.fetch` d'una URL `http` o `https` | `--allow-net` |
| `run:<nom>` | `build.run` de luna (`run:luna`), d'un programa que l'script ha compilat (`run:<el seu nom>`) o d'un programa de l'amfitrió | `--allow-run=<nom>` |
| `env:<NOM>` | `build.env("NOM")` | `--allow-env=<NOM>` |
| `read:<camí>` | llegir sota aquest directori | `--allow-read=<camí>` |

Les opcions `--allow-run`, `--allow-env` i `--allow-read` prenen una llista separada per comes, i permeten tot el seu tipus quan no tenen valor. `-A` ho permet tot. Posa a `Luna.toml` els permisos que un projecte sempre necessita:

```toml
[build]
allow = ["net", "run:docker"]
```

Quan l'script necessita un permís que no has donat i luna corre en un terminal, luna pregunta. `y` permet aquest accés per a aquesta ordre, `n` el refusa, i `A` permet tots els accessos d'aquest tipus per a aquesta ordre. No es recorda res. Sense terminal, o amb `--no-prompt`, l'accés es refusa, i el missatge anomena l'opció i l'entrada d'`allow` que el donen (`E1102`).

El sandbox confina el mateix script Lua: llegeix els fitxers del projecte i els de la instal·lació de luna que llegeix un compilador (els seus headers i els del runtime), i escriure fora de `build.out` es refusa (`E1103`). Un programa que permets que s'executi, luna i els programes que l'script ha compilat inclosos, corre amb els teus drets, fora del sandbox: amb `run:luna` l'script pot executar qualsevol ordre de luna, com `luna cc -o /qualsevol/lloc`. Compilar amb `build.cc` no necessita permís, i el compilador segueix les regles de l'script.

`allow` al `Luna.toml` d'un projecte que clones dona aquests permisos sense preguntar. Llegeix `[build]` i `build.lua` abans d'executar un projecte que no és teu.

## Compila sense programa Lua

Un projecte pot ser només el seu script de compilació. Defineix `entry = false`, i `luna build` executa l'script i instal·la el que ha fet a `dist/`, o al directori de `-o`:

```toml
[build]
entry = false
```

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/tool.c" } })
local tool = build.executable({ name = "tool", objects = objects })
build.install(tool, "bin/tool")
```

`luna run` no té cap programa per executar en un projecte així (`E1110`). `build.install` i el mateix binari no escriuen a través d'un enllaç: un `dist` que és un enllaç, o un directori de la destinació que ho és, es rebutja (`E1112`).

## Digues què has fet

`build.summary` diu a luna què ha fet l'script. luna l'escriu com a última línia de la compilació, amb el seu estil i en el seu idioma:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` és obligatori. `count` (un nombre enter), `unit`, `into` i `link` són text opcional. `message` substitueix la frase de luna, i els camps omplen les seves `{claus}`:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

Els colors arriben a un terminal i es treuen en un pipe o amb `NO_COLOR`. L'script no pot preguntar al terminal la seva profunditat, així que dona'n una a `color.paint`. Qualsevol altre caràcter de control es treu. `build.summary` són dades i no necessita permís. Crida'l una vegada: una segona crida, un camp que no existeix o un tipus equivocat és un error. Sense ell, una compilació sense programa Lua diu quants fitxers ha instal·lat.

## Fes servir els mòduls generats a l'editor

L'última execució també copia els mòduls i els fitxers a `.luna/build/` del projecte. `luna lint`, `luna doc` i `luna lsp` els llegeixen allà, així que `require("version")` té els seus tipus sense executar l'script. `luna init` afegeix `.luna/` a `.gitignore`. L'editor només ofereix `@std.build` a l'script de compilació. Amb diversos objectius, guarda els mòduls de l'últim. No s'escriu a través d'un enllaç: si `.luna` és un enllaç, luna ho avisa (`W1102`) i ho deixa tal com està.

## Mantén la compilació reproduïble

Les mateixes fonts donen el mateix binari, des de qualsevol directori. Els mòduls generats es diuen `@build/<nom>.lua`, i els objectes es compilen amb els prefix maps de luna. L'script no pot llegir el rellotge ni els nombres aleatoris: `os.time()` és `SOURCE_DATE_EPOCH`, o 0, i els nombres aleatoris són fixos. Les fonts C veuen el mateix: `__DATE__`, `__TIME__` i `__TIMESTAMP__` són aquesta data. `tostring` d'una taula o d'una funció mostra un número, no una adreça; l'ordre de `pairs` sobre claus que no són cadenes no és fix, així que no deixis que decideixi el que l'script genera. `SOURCE_DATE_EPOCH` és un nombre enter de segons en xifres; qualsevol altra cosa és `E1113`.

## Què pot anar malament

- L'script s'ha aturat amb un error: el missatge té la línia de `build.lua` (`E1101`).
- Un pas de C ha fallat: els missatges del compilador van primer (`E1106`).
- S'ha requerit `@std.build` fora de l'script de compilació (`E1111`).

## Vegeu també

- [Compila C amb luna cc](native.md): fes servir el compilador a mà.
- [Envia fitxers dins del binari](embed.md): llegeix els fitxers que genera l'script.
- [Configura un projecte](config.md): la taula `[build]`.
