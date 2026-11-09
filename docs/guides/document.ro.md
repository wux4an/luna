---
title: Documentează codul
order: 60
---

# Documentează codul

`luna doc` construiește un site de documentație din comentariile codului tău Lua. Un comentariu deasupra unei funcții o documentează, iar fiecare exemplu dintr-un comentariu rulează ca test. Acest ghid arată cum scrii comentariile, verifici exemplele și publici site-ul.

## Scrie un comentariu de documentație

Un comentariu de documentație începe cu `---` și stă chiar deasupra funcției sau tabelului pe care îl descrie. Prima sa propoziție este rezumatul care apare în liste. Liniile `---@param` și `---@return` dau tipurile valorilor. Un exemplu este un bloc `lua` în interiorul comentariului:

```lua no-run
local greet = {}

--- A greeting for `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

Exemplul din comentariu este un test. Arată valoarea pe care o returnează funcția, iar `luna test` o verifică.

## Citește un nume în terminal

Dă un nume lui `luna doc` ca să afișeze documentația lui în terminal. Pentru `greet.hello`, afișează semnătura funcției, rezumatul ei, parametrii și valorile returnate:

```sh
luna doc greet.hello
```

Un nume este căutat mai întâi în modulele proiectului, apoi în `@std`. Numele din `@std` se scriu cu prefixul, ca în cod: `luna doc @std.fs.read`. Un nume are nevoie de un proiect, adică un `Luna.toml` în director sau mai sus. În afara unui proiect, `luna doc greet.hello` se oprește imediat cu eroarea `E0715`. Numele din `@std` funcționează oriunde.

## Documentează fișiere

Dă lui `luna doc` calea uneia sau mai multor fișiere Lua ca să documenteze acele fișiere, într-un proiect sau nu:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

Terminalul arată fiecare modul din fișiere, cu fiecare element complet. Un argument este fișier când există ca fișier, sau când se termină în `.lua`. Un fișier `.lua` care nu există este eroarea `E0716`. Fișiere și un nume împreună sunt eroarea `E0717`.

Celelalte opțiuni funcționează și pe fișiere. `-o dir` și `--serve` fac un site doar cu acele fișiere. `--check` rulează exemplele lor și verifică documentația. `--coverage` și `--format` folosesc doar acele fișiere.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Citește documentația lui luna și @std

`luna doc @std` listează modulele bibliotecii standard în terminal, fiecare cu rezumatul său, iar `luna doc @std.fs.read` arată un nume. Ambele funcționează oriunde. `@std` nu scrie niciodată un site: `-o` și `--serve` cu el se opresc cu eroarea `E0718`. `--format md|json`, `--check` și `--coverage` funcționează cu `@std`; `--format` scrie la ieșirea standard.

Ca să citești toată documentația lui luna, ghidurile și referința `@std`, ca site, rulează:

```sh
luna --tour
```

Servește site-ul pe care l-a instalat build-ul lui luna lângă binar, pe `localhost`, de la portul 4242 (sau următorul liber), până apeși Ctrl-C.

Site-ul unui proiect leagă numele din `@std` doar când `[doc] std_url` spune unde este referința lor; fără el, sunt simplu cod.

## Verifică exemplele

`luna doc --check` rulează exemplele din documentație, cum face `luna test`. Nu scrie nimic. Un exemplu care eșuează este o eroare, cu codul `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Găsește numele fără documentație

`luna doc --coverage` arată partea din fiecare modul care are documentație și exemple:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Lint-urile `doc` verifică și comentariile. De exemplu, `broken-doc-link` raportează un link către un nume care nu există. Vezi [Codurile de eroare și de lint](../reference/codes.md).

## Construiește site-ul

Rulează `luna doc` fără un nume. Scrie site-ul în `dist/doc`, care este `output` din `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Deschide `dist/doc/index.html` într-un browser. Site-ul este un director cu fișiere statice. Copiază directorul pe orice server web ca să îl publici.

Ca să vezi modificările în timp ce editezi, rulează `luna doc --serve`. Servește site-ul pe `localhost`, îl reconstruiește la fiecare modificare și reîncarcă browserul.

## Adaugă ghiduri

Fiecare fișier Markdown din `docs` este o pagină a site-ului. Un ghid începe cu un front matter care îi dă titlul și locul în bara laterală:

```md
---
title: Your first project
order: 30
---
```

Directorul `docs` este cel implicit. Setează `guides` în `[doc]` ca să folosești alt director. Ca să legi un element din cod, pune numele său între paranteze pătrate și în font de cod, ca în ``[`greet.hello`]``.

## Traduce ghidurile

Scrie o traducere ca fișier Markdown lângă original. Adaugă limba în nume, înainte de `.md`: `docs/start/hello.md` în spaniolă este `docs/start/hello.es.md`, iar pagina principală `docs/index.md` este `docs/index.es.md`. Nu se configurează nimic.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Limbile sunt valorile pe care le poate lua `language` în `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` și `ca`. Un nume ca `v1.2.md` este un ghid obișnuit, pentru că `2` nu este o limbă.

`luna doc` construiește site-ul o dată pentru fiecare limbă pe care o găsește. Limba ghidurilor (`language`, `en` implicit) este în rădăcina site-ului. Fiecare altă limbă are propriul director: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. În fiecare limbă:

- Textul site-ului (Search, Parameters, Returns) este în acea limbă.
- Un ghid este traducerea sa, când există. Altfel este originalul, cu o notă care spune că nu este tradus încă.
- Paginile modulelor și tipurilor sunt aceleași. Comentariile de documentație nu se traduc.
- Fiecare ghid are titlul și `order` din propriul front matter.
- Un link către alt ghid, cum ar fi `[next](next.md)`, duce la pagina din aceeași limbă.
- Căutarea, indexul și copiile Markdown sunt cele ale acelei limbi.

Când site-ul are mai multe limbi, bara de sus are un meniu pentru a schimba limba. Fiecare intrare este un link către aceeași pagină.

O traducere este un ghid, iar codul ei poate fi diferit de al originalului. `luna test` și `luna doc --check` îi rulează exemplele ca teste proprii și verifică blocurile sale `no-run`.

O traducere are nevoie de originalul ei. Dacă `docs/start/hello.md` nu există, `docs/start/hello.es.md` este o eroare, `E0714`, care numește fișierul. O traducere în limba ghidurilor este și ea o eroare.

## Setează site-ul

Tabelul `[doc]` din `Luna.toml` setează titlul, logo-ul, culoarea de accent și link-urile către fișierele sursă. Vezi [Luna.toml](../reference/toml.md).

## Schimbă culorile

Setează culorile site-ului în `[doc.theme]`, iar culorile temei sale întunecate în `[doc.theme.dark]`. Fiecare nume este opțional:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Construiește din nou site-ul ca să le vezi. Fiecare nume pe care îl acceptă tema este în [`[doc.theme]`](../reference/toml.md#doctheme).

## Ce poate merge prost

- Un exemplu care eșuează oprește `luna doc --check` cu codul de ieșire `1`. Citește mesajul: el numește linia din comentariu.
- O traducere fără original oprește `luna doc`, `luna doc --check` și `luna test` cu `E0714`. Scrie originalul sau redenumește fișierul.
- Un nume privat, cum ar fi `_helper` sau unul marcat cu `---@private`, este lăsat afară din site. Folosește `--private` ca să îl incluzi.

## Vezi și

- [Organizează și filtrează testele](tests.md): testele pe care le rulează `luna test`, cu exemplele.
- [Configurează un proiect](config.md): setările `[doc]` din `Luna.toml`.
