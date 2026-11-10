---
title: Configurează linterul
order: 40
---

# Configurează linterul

`luna lint` verifică codul Lua pentru erori, greșeli și stil. Fiecare constatare are un cod, un nume, un grup și un nivel. Nivelul decide dacă o constatare este o eroare, un avertisment sau este tăcută. Acest ghid arată cum citești constatările, cum schimbi nivelurile lor și cum repari ce poate repara luna.

## Rulează linterul

Rulează `luna lint` într-un proiect (un director cu un `Luna.toml`, sau aflat în interiorul unui astfel de director) ca să verifici fișierele lui. În afara unui proiect, `luna lint` fără căi eșuează cu eroarea `E0612`; numește fișierele sau directoarele de verificat. Dă o cale ca să verifici doar acel fișier sau director:

```sh
luna lint
luna lint src/typo.lua
```

Acest fișier are un câmp scris greșit, `raed` în loc de `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

Afișarea implicită arată codul, linia sursă și o notă cu numele și grupul:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Opțiunea `--format short` afișează câte o linie pentru fiecare constatare. Este utilă în editoare și în scripturi:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Folosește `luna --explain` cu codul sau cu numele ca să citești ce înseamnă constatarea și cum se repară. De exemplu, `luna --explain L1002` și `luna --explain undefined-field` explică aceeași constatare.

## Schimbă nivelul pentru o singură rulare

Fiecare opțiune primește un cod, un nume sau un grup:

- `-A` (allow) ascunde constatarea.
- `-W` (warn) o raportează ca avertisment.
- `-D` (deny) o face eroare.

`-D warnings` transformă fiecare avertisment într-o eroare. Folosește-o în CI, ca un avertisment să facă compilarea să eșueze. Acest fișier are o variabilă locală nefolosită:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Același fișier cu `-A unused-local` nu dă niciun rezultat:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Codul de ieșire al lui `luna lint` este `1` când există o eroare și `0` în caz contrar. Avertismentele nu schimbă codul de ieșire, decât dacă `-D` le face erori. Afișarea implicită a aceluiași fișier arată avertismentul:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Setează nivelurile în Luna.toml

Setează nivelurile unui proiect în `[lint.levels]`. O cheie este un cod, un nume sau un grup, iar valoarea ei este `"allow"`, `"warn"` sau `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

Opțiunile din linia de comandă au prioritate față de `Luna.toml`. Grupurile și nivelurile lor implicite sunt în [Coduri de erori și de lint](../reference/codes.md).

## Ascunde o linie

Când o constatare este corectă pentru o linie, ascunde-o cu un comentariu deasupra liniei. Folosește numele lintului după două puncte:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Cu comentariul, `luna lint` nu raportează nimic pentru acest fișier:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Repară ce poate repara luna

`luna lint --fix` aplică reparațiile sigure. Apoi raportează ce a rămas. De exemplu, scoate `= nil` dintr-o variabilă locală care pornește fără valoare și transformă `not (x == 2)` în `x ~= 2`. Înainte de reparare, fișierul era:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

După reparare, fișierul arată așa:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Oprește o compilare la o eroare

`luna build` rulează linterul înainte să compileze un program. O constatare cu nivelul `deny` oprește compilarea, iar compilarea o raportează cu codul `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Repară constatarea sau compilează cu `--no-lint` când trebuie totuși să compilezi programul. Același lucru este valabil pentru `luna run` și `luna test`: după un eșec, ele afișează linia de ajutor a linterului, iar `--no-lint` o dezactivează.

## Sari peste fișiere

Adaugă șabloane glob în `exclude` din `[lint]` ca să sari peste fișiere și directoare. Șabloanele sunt relative la proiect:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` listează numele globale pe care le definește proiectul. Linterul nu le raportează ca nedefinite.

## Ce poate merge greșit

- `luna lint` nu raportează nimic pentru un fișier cu o problemă: verifică dacă fișierul se află în căile pe care le dai și dacă `exclude` nu îl potrivește.
- Linterul are nevoie de un director de cache. Fără `HOME`, `LUNA_CACHE_DIR` sau `XDG_CACHE_HOME`, se oprește cu o eroare. Vezi [Variabile de mediu](../reference/environment.md).
- `LUNA_LINT=off` dezactivează verificările din `luna build`, `luna run` și `luna test`. `luna lint` rulează în continuare.

## Vezi și

- [Coduri de erori și de lint](../reference/codes.md): grupurile, codurile și nivelurile lor.
- [Luna.toml](../reference/toml.md): tabelul `[lint]`.
- [Formatează codul](format.md): aspectul codului, pe care linterul îl verifică și el.
