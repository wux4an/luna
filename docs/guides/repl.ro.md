---
title: Încearcă cod în REPL
order: 5
---

# Încearcă cod în REPL

REPL-ul este locul unde scrii Lua și vezi rezultatele pe loc. Folosește-l ca să încerci o idee, să explorezi o funcție din [`@std.fs`] sau să încarci modulele proiectului tău și să le apelezi. `luna -e` și `luna -` rulează cod care nu e într-un fișier.

## Pornește-l

Rulează `luna repl`. Dacă rulezi `luna` singur, într-un terminal, e același lucru.

```sh
luna repl
```

Într-un terminal cu culori, luna te întâmpină cu o placă, iar luna zilei e în cadrul ei. Un terminal îngust, sau fără culori, primește o singură linie. `luna repl -q` pornește fără bun venit și se termină fără rămas-bun.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Citește un fișier întreg și îi întoarce conținutul ca octeți.
```

## Scrie cod

- **O expresie își arată valoarea.** `x = 1` nu afișează nimic, iar `x` afișează `1`. Mai multe valori sunt separate prin tab-uri, ca la `print`.
- **O instrucțiune neterminată continuă pe linia următoare.** Promptul `…` e indentat după blocurile deschise. Apasă `Alt-Enter` ca să adaugi o linie la o intrare deja completă. O linie goală după o intrare deschisă o rulează, și eroarea se vede.
- **Un `local` de nivel superior rămâne viu.** `local fs = require("@std.fs")` pe o linie, `fs.read` pe următoarea. Diferă de Lua într-un punct: un nume declarat din nou (`local x = 1`, apoi `local x = 2`) este o singură variabilă, deci o funcție care a folosit primul `x` îl vede pe al doilea.
- **`_` ține ultimul rezultat.** `_1`, `_2` și celelalte țin fiecare valoare a lui.
- **O listă de înregistrări este un tabel** când încape în terminal.
- **O eroare e arătată cum arată luna toate erorile**, cu codul ei și traceback-ul codului tău doar. Sesiunea merge mai departe.

Ctrl-C șterge intrarea; cu intrarea goală, iese din REPL, ca Ctrl-D. Cât timp rulează cod, îl oprește și afișează `interrupted`; ce a rulat înainte rămâne. Codul blocat într-o singură funcție C nu ajunge niciodată într-un loc unde luna îl poate opri: apasă Ctrl-C de două ori într-o secundă și REPL-ul se termină.

## Taste

| Tastă | Face |
|---|---|
| Săgeți, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | mută pe caracter, la începutul și sfârșitul liniei, pe cuvânt |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | taie un cuvânt, până la început, până la sfârșit, și lipește |
| `Sus`, `Jos` | parcurg istoricul după ce ai scris |
| `Ctrl-R` | caută în istoric |
| `Tab` | completează un nume |
| `Ctrl-L` | curăță ecranul |
| `Ctrl-C` | șterge intrarea; cu intrarea goală, iese |
| `Ctrl-D` | iese, cu intrarea goală |

Istoricul se păstrează în `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), citibil doar de tine. O intrare care începe cu un spațiu nu se păstrează.

## Completează nume

`Tab` completează ce există cu adevărat: numele sesiunii tale, câmpurile unei valori (`string.fo` devine `string.format`) și, în `require("…")`, modulele din [`@std`] și ale proiectului tău. luna citește numele fără să apeleze vreo funcție de-a ta.

Un candidat se inserează. Cu mai mulți, luna inserează ce au în comun și arată un meniu sub linie. `Tab` și săgețile se mișcă în el, `Enter` ia numele, iar `Escape` îl închide. Meniul spune ce e numele selectat și, când luna știe, rezumatul lui.

În interiorul unui apel al unei funcții documentate, un indiciu estompat după linie arată semnătura ei: `fs.read(` arată `@std.fs.read(path)`. Documentația se construiește în fundal prima dată când e cerută, deci promptul nu așteaptă niciodată.

## Comenzi

O linie care începe cu `:` este o comandă a REPL-ului.

| Comandă | Face |
|---|---|
| `:help` | tastele și comenzile |
| `:doc <nume>` | documentația unui nume, așa cum o arată `luna doc`: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <fișier>` | rulează un fișier în sesiune: globalele lui devin ale sesiunii, localele rămân ale lui |
| `:reload [modul]` | uită un modul, sau toate modulele proiectului care sunt încărcate, ca următorul `require` să-l ruleze din nou |
| `:reset` | o ia de la capăt cu o sesiune nouă |
| `:clear` | curăță ecranul |
| `:quit` | iese |

## Sarcini

O sarcină pornită de [`@std.async`] continuă să ruleze cât timp scrii, iar ce afișează apare deasupra promptului. O expresie a cărei valoare e o sarcină este așteptată, și rezultatele ei se afișează:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Atribuie sarcina ca s-o păstrezi fără să aștepți: `t = async.spawn(…)`.

## Într-un proiect

Pornit într-un proiect (un director cu `Luna.toml`, sau sub unul), REPL-ul găsește modulele cum le găsește `luna run`: directorul intrării, `lib/` al ei, bibliotecile din `Luna.lock` și modulele pe care le generează `build.lua`. Intrarea însăși nu se rulează.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

După ce schimbi un fișier, `:reload` îl rulează din nou la următorul `require`. Un proiect care construiește module C cu `build.lua` primește un avertisment: luna nu încarcă obiecte partajate, deci acele module nu pot fi cerute în REPL. Rulează codul într-un program care le leagă, cu `luna run` sau `luna test`.

## Pe un pipe

Când intrarea nu e un terminal, `luna repl` citește câte o intrare și scrie rezultatele fără culori, fără editare și fără prompt. Așa îl folosesc scripturile și agenții:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Se termină cu starea 0, sau 1 dacă ultima intrare a eșuat.

O primă linie care începe cu `#!` este sărită. O expresie a cărei valoare este o sarcină este așteptată, iar o sarcină care nu se termină niciodată ține sesiunea în așteptare: atribuie-o (`t = async.spawn(…)`) ca să o lași să ruleze, sau dă fiecărei intrări o limită de timp cu `luna repl --timeout 5`. Ce tipărește o intrare este scris înainte de a citi următoarea.

## Rulează cod fără fișier

`luna -e` rulează codul care îi urmează, ca `-c` din Python. Argumentele de după sunt în `arg` și `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` rulează programul pe care îl citește de la intrarea standard:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` face la fel și acceptă flagurile lui `luna run`.

Amândouă rulează cum rulează `luna run` un fișier: aceleași module, aceleași coduri de ieșire, iar sarcinile din [`@std.async`] sunt așteptate la sfârșit. Nu rulează `build.lua`.

## Rulează cod într-o cutie

REPL-ul rulează codul tău într-o cutie din [`@std.sandbox`], iar programele tale pot face la fel. O cutie e o stare Lua proprie, cu globalele, modulele și memoria ei, și poate fi limitată în timp și în instrucțiuni:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

O limită este verificată între instrucțiuni. Un singur apel lung la o funcție C, cum ar fi un tipar Lua care se întoarce fără sfârșit, este atins doar când se întoarce.
