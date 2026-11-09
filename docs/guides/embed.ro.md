---
title: Livrează fișiere în interiorul binarului
order: 100
---

# Livrează fișiere în interiorul binarului

[`@std.embed`] pune fișiere într-un binar. Un program pe care îl face `luna build` poate citi o schemă, un șablon sau o pagină web din interiorul său, deci binarul rulează fără alt fișier lângă el. Acest ghid încorporează un fișier și un set de fișiere, apoi le citește.

Exemplele de mai jos au nevoie de fișiere lângă script. Blocurile lor nu rulează în teste, deci sunt arătate așa cum sunt scrise.

## Încorporează un fișier

[`embed.file`] declară un fișier și returnează conținutul său. Dă-i o cale literală, un șir scris în cod, ca `luna build` să găsească fișierul. Cu `schema.sql` lângă script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Sub `luna run`, fișierul este citit de pe disc când se rulează apelul. Într-un binar, fișierul este în program, iar discul nu este citit.

## Încorporează un set de fișiere

[`embed.files`] declară fiecare fișier care se potrivește cu modelele sale. Returnează un sistem de fișiere doar pentru citire, cu funcțiile `read`, `list`, `exists` și `size`. Modelele folosesc regulile lui [`pattern.match`]. Cu fișierele `static/index.html` și `static/style.css` lângă script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Construiește un binar cu fișierele

`luna build` găsește apelurile `embed.file` și `embed.files` din program și citește fișierele la momentul compilării. Un binar construit așa rulează oriunde, chiar și după ce directorul este șters:

```sh
luna build app.lua -o app
```

Argumentele lui `embed` trebuie să fie șiruri literale. O cale construită la rulare, cum ar fi `embed.file(dir .. "/x.sql")`, nu este găsită de `luna build`, iar binarul eșuează când se rulează apelul.

## Ce poate merge prost

- Un model fără niciun fișier potrivit este o eroare. `luna build` o raportează, iar sub `luna run` apelul ridică o eroare.
- Lint-ul `embed-unresolved` (`L1052`) raportează un apel pe care `luna build` nu îl poate rezolva, cum ar fi o cale care nu este literală. Un lint de corectitudine oprește build-ul până repari apelul.
- Un fișier care se schimbă după build nu este în binar. Compilează din nou ca să încorporezi textul modificat.

## Vezi și

- [Fă un binar mai mic](size.md): ce adaugă fiecare fișier la binar.
- [Citește, scrie și urmărește fișiere](files.md): citirea fișierelor la rulare, de pe disc.
