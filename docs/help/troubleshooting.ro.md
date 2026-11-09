---
title: Depanare
order: 20
---

# Depanare

Fiecare secțiune începe cu textul pe care îl afișează luna, copiat dintr-o rulare reală. Apoi dă cauza și remedierea. Mesajele proprii ale lunii urmează `LUNA_LANG`, iar codurile rămân aceleași. Mesajele de mai jos sunt în engleză.

## Comandă sau steag necunoscut

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Cauza: numele comenzii nu este unul pe care îl are luna. Când luna găsește unul apropiat, îl sugerează.

Remedierea: citește comenzile cu `luna --help`, iar steagurile unei comenzi cu `luna <command> --help`. Codul de ieșire este `2`.

## Un script nu este găsit

```text
luna: cannot open missing.lua: No such file or directory
```

Cauza: calea este greșită. O cale relativă pornește din directorul curent.

Remedierea: verifică calea sau rulează comanda din directorul care conține scriptul.

## Un modul nu este găsit

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Cauza: `require("helper")` caută `helper.lua` lângă scriptul de intrare, apoi în directorul lui `lib/`. Mesajul listează locurile căutate.

Remedierea: mută `helper.lua` lângă scriptul de intrare sau în `lib/`. Sau schimbă numele din `require`. Modulele din `@std` se numesc `@std.<name>`, ca în `require("@std.fs")`.

## Un câmp este nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Cauza: `fs.raed` nu este un câmp al modulului. Numele este scris greșit. Linterul a găsit câmpul și o spune în linia `help:`.

Remedierea: verifică scrierea față de referința modulului. De exemplu, `fs.read` citește un fișier. Linia `help:` apare doar când luna poate rula linterul. Are nevoie ca `HOME` sau `LUNA_CACHE_DIR` să fie setat, iar `LUNA_LINT` nu trebuie să fie `off`.

## Un șir nu este închis

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Cauza: șirul începe cu `"`, iar pe acea linie nu există un `"` care să îl închidă.

Remedierea: închide șirul. Pentru text care se întinde pe mai multe linii, folosește un șir lung, care începe cu `[[` și se termină cu `]]`.

## Luna.toml este respins

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Cauza: un nume de pachet folosește litere mici, cifre, `_` și `-`, iar începe cu o literă. Numele `Hello` încalcă regula.

Remedierea: scrie `name = "hello"`. Un proiect fără tabelul `[package]` eșuează cu `Luna.toml: package: required table` și codul `E0603`. Fiecare cheie și valorile ei permise sunt în [Luna.toml](../reference/toml.md).

## O țintă este refuzată

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Cauza: luna construiește doar binare Linux. Windows, macOS și WebAssembly sunt planificate.

Remedierea: construiește pentru una dintre țintele din [Ținte și moduri de optimizare](../reference/targets.md).

## Un fișier de ieșire pentru mai multe ținte

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Cauza: `-o` numește un singur fișier. Mai multe ținte au nevoie de câte un fișier fiecare.

Remedierea: elimină `-o`, sau rulează `luna build` o dată pentru fiecare țintă, cu propriul `-o`.

## Niciun loc pentru cache

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Cauza: `luna build` își păstrează cache-ul într-un director. Folosește `LUNA_CACHE_DIR`, apoi `XDG_CACHE_HOME`, apoi `HOME`. Niciunul nu este setat într-un mediu gol, cum este `env -i`.

Remedierea: setează `HOME`, sau setează `LUNA_CACHE_DIR` la un director în care poți scrie. Vezi [Variabile de mediu](../reference/environment.md).

## Niciun test găsit

```text
no tests found
```

Cauza: niciun fișier din director nu se numește `test_*.lua` sau `*_test.lua`. În acest caz, luna iese cu `0`, deci o verificare dintr-un script nu eșuează.

Remedierea: numește fișierele de test `*_test.lua`, sau dă un fișier direct lui `luna test`: `luna test tests/greet_test.lua`.

## Un fișier de test nu există

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Cauza: calea dată lui `luna test` nu există.

Remedierea: verifică calea. O cale relativă pornește din directorul curent.

## Un test eșuează

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Cauza: o aserțiune nu s-a confirmat, sau testul a ridicat o eroare. Linia este cea a aserțiunii. Mesajul spune ce se aștepta și ce a venit.

Remedierea: repară codul sau valoarea așteptată, dacă așteptarea este greșită. Codul `E0801` este explicat de `luna --explain E0801`.

## Formatatorul ar schimba un fișier

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Cauza: `luna fmt --check` compară fiecare fișier cu textul lui formatat. Numește fișierele care diferă și iese cu `1`.

Remedierea: rulează `luna fmt` fără `--check`, care scrie textul formatat. Apoi rulează din nou `luna fmt --check`.

## Eroare la rulare cu traceback

Un script care eșuează afișează eroarea cu codul ei, apoi un traceback. Traceback-ul listează liniile care rulau, cea mai recentă prima. Vezi [Coduri de eroare și de lint](../reference/codes.md) pentru cod.

## Vezi și

- [Comanda luna](../reference/cli.md): fiecare comandă și fiecare steag.
- [Coduri de eroare și de lint](../reference/codes.md): ce înseamnă fiecare cod.
