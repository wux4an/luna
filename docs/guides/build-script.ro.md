---
title: Rulează cod înainte de compilare
order: 120
---

# Rulează cod înainte de compilare

Un proiect poate avea un `build.lua` în rădăcină. `luna build` îl rulează înainte să compileze programul, cum rulează Cargo `build.rs`. Scriptul generează module și fișiere Lua, compilează C cu compilatorul lui luna, descarcă surse, rulează unelte și spune ce să lege. Apoi compilarea continuă cu ce a făcut scriptul.

Scriptul folosește [`@std.build`], care există doar în `build.lua`. Exemplele de mai jos sunt arătate așa cum se scriu în acel fișier, deci blocurile lor nu rulează în teste.

## Când rulează scriptul

`luna build`, `luna run` și `luna test` rulează întâi `build.lua`, în modul proiect. `luna run app.lua` și `luna build app.lua` nu-l rulează niciodată, iar `luna lint`, `luna doc` și `luna lsp` citesc ce a generat ultima rulare.

`luna build` rulează scriptul o dată pentru fiecare țintă. `luna run` și `luna test` îl rulează pentru această mașină, în modul `debug`.

Scriptul rulează din nou doar când s-a schimbat ceva ce a citit: un fișier citit, fișierele pe care le include o sursă C, o variabilă de mediu, o permisiune dată sau refuzată, `build.lua` însuși, luna, ținta, modul, `SOURCE_DATE_EPOCH` sau `[build]`. Altfel, luna refolosește rezultatele. Un fișier pe care îl citește doar o unealtă, ca o schemă, cere `build.input("schema.sql")`.

Ca să folosești alt fișier, sau niciunul, setează `script` în `Luna.toml`:

```toml
[build]
script = "tools/build.lua"
```

`script = false` nu rulează niciun script.

## Generează un modul și un fișier

`build.module` adaugă un modul Lua la program. `build.file` adaugă un fișier pe care [`embed.file`] îl citește ca `@build/<cale>`:

```lua ignore
local build = require("@std.build")

build.module("version", ("return %q"):format(build.package.version))
build.file("banner.txt", "built by luna\n")

if build.target.os == "linux" then
  build.module("platform", 'return "linux"')
end
```

Programul apelează `require("version")` și `embed.file("@build/banner.txt")`. Merg la fel în `luna run`, `luna test` și într-un binar compilat. Modulul nu poate avea numele unui modul din sursele tale: aceasta este eroarea `E1104`.

`build.target` este pentru ce e făcut programul, iar `build.host` este mașina care rulează compilarea. Ca să dai formă programului, folosește `build.target`.

## Compilează C într-un modul nativ

`build.cc` compilează C și C++ cu compilatorul lui luna, pentru țintă sau, cu `host = true`, pentru această mașină. `build.native` leagă obiectele în program ca modul:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "c/fast.c" }, defines = { "FAST=1" } })
build.native("fast", objects)
```

Fișierul C exportă `luaopen_fast`, iar programul apelează `require("fast")`. Un program care nu cere modulul nu îl conține. Obiectele sunt păstrate în cache după ce citește compilatorul, deci a doua rulare nu compilează nimic.

Compilatorul urmează regulile scriptului. Scrie doar în cache-ul lui luna, iar un fișier pe care îl citește (un antet, un fișier de `#embed`, o sursă) în afara proiectului cere `read:<cale>` (`E1102`). `flags` primește doar flaguri care nu pot numi un fișier: avertismente (`-W<nume>`), optimizare (`-O`), opțiuni de generare a codului din `-f` (`-fPIC`, `-fvisibility=hidden`, `-fno-strict-aliasing`…), `-m`, `-g`, `-D`, `-U` și `-std`. Orice alt flag (`-o`, `-MF`, `-include`, `-I`, `@fișier`, `-fproc-stat-report=…`) este refuzat (`E1103`): folosește `includes`, `defines` și `std`. O sursă poate întreba cu `__has_include` dacă există un fișier în afara proiectului; nu află nimic mai mult. O sursă este C sau C++ (`.c`, `.cc`, `.cpp`, `.cxx`): fișierele assembly, și assembly-ul inline cu `.incbin`, `.include`, `.macro` sau `.rept` (assembler-ul citește fișiere pe care lista de dependențe nu le arată), sunt refuzate (`E1103`).

luna este un binar static și nu încarcă obiecte partajate, deci un modul nativ este legat într-un program. `luna build` îl leagă. `luna run` compilează proiectul pentru această mașină în modul `debug` și rulează acel program. `luna test` face la fel pentru fiecare fișier de test care cere un modul nativ (direct sau printr-un modul din `src/`): compilează fișierul într-un program pentru această mașină în modul `debug` și îl rulează cu același raport, filtru, limită de timp și snapshot-uri. Fișierele care nu cer niciunul rulează în interiorul lui luna ca întotdeauna. Doar benchmark-urile (`--bench`) și doctest-urile nu pot încărca un modul nativ (`E1108`). `require`-urile unui fișier de test se caută când se compilează programul, așa cum le caută `luna build`: un nume scris ca șir. Un `package.path` pe care îl schimbă fișierul, sau un nume pe care îl calculează, nu este urmat. Aceste programe se leagă unul câte unul, chiar și cu `-j`.

## Rulează unelte și descarcă surse

`build.run` rulează luna însuși, un program pe care scriptul l-a compilat, sau un program al gazdei. Fiecare cere permisiunea `run`, mai jos. Nu folosește shell. `build.executable` leagă o unealtă, iar `inputs` numește fișierele pe care le citește doar unealta:

```lua ignore
local build = require("@std.build")

local objects = build.cc({ sources = { "tools/gen.c" }, host = true })
local gen = build.executable({ name = "gen", objects = objects, host = true })
local result = assert(build.run(gen, { "--table" }, { inputs = { "data.csv" } }))
build.module("table", "return " .. ("%q"):format(result.stdout))
```

`build.fetch` descarcă un fișier o dată. Tu dai SHA-256 al fișierului, iar luna îl verifică înainte ca ceva să folosească octeții. Un fișier cu alt hash oprește compilarea (`E1109`). Fișierul este păstrat după hash, deci o a doua compilare nu îl descarcă din nou. Un script citește doar ce a descărcat, nu ce au descărcat alte proiecte:

```lua ignore
local build = require("@std.build")

local dir = assert(build.fetch({
  url = "https://example.org/lib-1.2.tar.gz",
  sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  extract = { strip = 1 },
}))
build.native("lib", build.cc({ sources = { "c/glue.c" }, includes = { "c" } }))
```

## Dă permisiuni

Scriptul rulează într-un sandbox. Codul lui citește fișierele proiectului și pe cele din instalarea lui luna pe care le citește un compilator (anteturile lui și ale runtime-ului), și scrie doar în `build.out`; luna scrie ce cere scriptul (`build.module`, `build.file`, `build.install`) și copia editorului, niciodată printr-o legătură. Orice altceva este o permisiune, ca în Deno:

| Permisiune | Permite | Opțiune |
|---|---|---|
| `net` | `build.fetch` al unui URL `http` sau `https` | `--allow-net` |
| `run:<nume>` | `build.run` al lui luna (`run:luna`), al unui program compilat de script (`run:<numele lui>`) sau al unui program al gazdei | `--allow-run=<nume>` |
| `env:<NUME>` | `build.env("NUME")` | `--allow-env=<NUME>` |
| `read:<cale>` | citirea sub acel director | `--allow-read=<cale>` |

Opțiunile `--allow-run`, `--allow-env` și `--allow-read` primesc o listă separată prin virgule și permit tot ce ține de felul lor când nu au valoare. `-A` permite tot. Pune în `Luna.toml` permisiunile de care un proiect are mereu nevoie:

```toml
[build]
allow = ["net", "run:docker"]
```

Când scriptul are nevoie de o permisiune pe care nu ai dat-o și luna rulează într-un terminal, luna întreabă. `y` permite acel acces pentru această comandă, `n` îl refuză, iar `A` permite toate accesele de acel fel pentru această comandă. Nimic nu se reține. Fără terminal, sau cu `--no-prompt`, accesul este refuzat, iar mesajul numește opțiunea și intrarea din `allow` care îl dau (`E1102`).

Sandbox-ul închide scriptul Lua însuși: citește fișierele proiectului și pe cele din instalarea lui luna pe care le citește un compilator (anteturile lui și ale runtime-ului), iar scrierea în afara `build.out` este refuzată (`E1103`). Un program pe care îl permiți să ruleze, luna și programele compilate de script incluse, rulează cu drepturile tale, în afara sandbox-ului: cu `run:luna` scriptul poate rula orice comandă luna, ca `luna cc -o /oriunde`. Compilarea cu `build.cc` nu cere permisiune, iar compilatorul urmează regulile scriptului.

`allow` din `Luna.toml` al unui proiect clonat dă acele permisiuni fără să întrebe. Citește `[build]` și `build.lua` înainte să rulezi un proiect care nu e al tău.

## Compilează fără program Lua

Un proiect poate fi doar scriptul lui de compilare. Setează `entry = false`, iar `luna build` rulează scriptul și instalează ce a făcut în `dist/`, sau în directorul lui `-o`:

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

`luna run` nu are ce program să ruleze într-un astfel de proiect (`E1110`). `build.install` și binarul însuși nu scriu printr-o legătură: un `dist` care este o legătură, sau un director al destinației care este una, este refuzat (`E1112`).

## Spune ce ai făcut

`build.summary` îi spune lui luna ce a făcut scriptul. luna îl scrie ca ultimă linie a compilării, în stilul și în limba lui:

```lua ignore
build.summary({ made = "site", count = 12, unit = "pages", into = "dist", link = "dist/index.html" })
```

```text
● built site: 12 pages in dist
  dist/index.html
```

`made` este obligatoriu. `count` (un număr întreg), `unit`, `into` și `link` sunt text opțional. `message` înlocuiește fraza lui luna, iar câmpurile umplu `{acoladele}` ei:

```lua ignore
local color = require("@std.color")

build.summary({
  made = "site", count = 12, unit = "pages", into = "dist",
  message = "{made} ready: " .. color.paint("{count}", { fg = "green" }, 16) .. " {unit} in {into}",
})
```

Culorile ajung la un terminal și sunt scoase într-un pipe sau cu `NO_COLOR`. Scriptul nu poate întreba terminalul ce adâncime are, așa că dă una lui `color.paint`. Orice alt caracter de control este scos. `build.summary` este informație și nu cere permisiune. Cheamă-l o dată: un al doilea apel, un câmp care nu există sau un tip greșit este o eroare. Fără el, o compilare fără program Lua spune câte fișiere a instalat.

## Folosește modulele generate în editor

Ultima rulare copiază și modulele și fișierele în `.luna/build/` din proiect. `luna lint`, `luna doc` și `luna lsp` le citesc de acolo, deci `require("version")` are tipurile lui fără să ruleze scriptul. `luna init` adaugă `.luna/` în `.gitignore`. Editorul oferă `@std.build` doar în scriptul de compilare. Cu mai multe țintă-uri, păstrează modulele ultimului. Nu se scrie printr-o legătură: dacă `.luna` este o legătură, luna o semnalează (`W1102`) și o lasă așa.

## Păstrează compilarea reproductibilă

Aceleași surse dau același binar, din orice director. Modulele generate se numesc `@build/<nume>.lua`, iar obiectele sunt compilate cu prefix map-urile lui luna. Scriptul nu poate citi ceasul sau numerele aleatoare: `os.time()` este `SOURCE_DATE_EPOCH`, sau 0, iar numerele aleatoare sunt fixe. Sursele C văd același lucru: `__DATE__`, `__TIME__` și `__TIMESTAMP__` sunt acea dată. `tostring` al unui tabel sau al unei funcții arată un număr, nu o adresă; ordinea `pairs` peste chei care nu sunt șiruri nu este fixă, deci nu o lăsa să decidă ce generează scriptul. `SOURCE_DATE_EPOCH` este un număr întreg de secunde în cifre; orice altceva este `E1113`.

## Ce poate merge prost

- Scriptul s-a oprit cu o eroare: mesajul are linia din `build.lua` (`E1101`).
- Un pas C a eșuat: mesajele compilatorului vin primele (`E1106`).
- `@std.build` a fost cerut în afara scriptului de compilare (`E1111`).

## Vezi și

- [Compilează C cu luna cc](native.md): folosește compilatorul de mână.
- [Livrează fișiere în interiorul binarului](embed.md): citește fișierele pe care le generează scriptul.
- [Configurează un proiect](config.md): tabelul `[build]`.
