---
title: Folosește bibliotecile altora
order: 85
---

# Folosește bibliotecile altora

Un proiect poate folosi o bibliotecă Lua dintr-un depozit git. `luna add` o numește o dată, `Luna.lock` o fixează la octeți exacți, iar `luna run`, `luna test`, `luna build`, `luna lint` și `luna lsp` îi găsesc modulele ca și cum ar fi ale tale. Luna nu are nevoie de programul git: descarcă prin HTTPS și compilează C cu propriul compilator. Acest ghid arată cum adaugi, actualizezi și elimini o dependență.

## Adaugă o dependență

Numește un depozit git ca în Go, fără schemă:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna scrie cerința în tabelul `[dependencies]` din `Luna.toml`, fixează fișierele exacte în `Luna.lock` (fă commit la ambele) și ține o copie a modulelor în `.luna/deps/`, pe care o citește editorul. Apoi `require("json")` funcționează.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

O cerință git `v0.1.2` acceptă tag-uri mai noi compatibile (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fixează un commit.

## Schimbă o versiune

`luna add nume@versiune` stabilește o cerință, `@commit` fixează un commit, iar `@latest` actualizează. Nimic altceva nu se mută dacă nu ceri: o versiune din `Luna.lock` care satisface încă toate cerințele este păstrată.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Ține fișierele fidele codului

`luna tidy` citește modulele pe care le cere codul tău. Adaugă dependențele din `Luna.toml` care lipsesc din `Luna.lock`, le elimină pe cele pe care nimic nu le cere, descarcă fișierele lipsă și verifică fiecare arbore fixat cu hash-ul lui. `luna tidy --check` nu schimbă nimic și iese cu 1 dacă ceva s-ar schimba, util în CI.

```sh
luna tidy
luna tidy --check
```

Un modul pe care nicio dependență nu îl oferă este eroarea `E1202`, iar luna nu ghicește niciodată de unde vine: indică sursa cu `luna add`.

## C într-o dependență

O dependență poate aduce cod C prin `build.lua`. Luna rulează acel script în sandbox-ul de compilare când proiectul tău se compilează, rulează sau se testează, compilează C-ul cu propriul compilator pentru fiecare țintă și leagă modulul doar în programele care îl cer. Ce cere scriptul (descărcare cu `build.fetch`, rularea unui program) are nevoie de permisiunea ta, cerută în numele dependenței; `--allow-run=<program>` sau `-A` la `luna build`, `luna run` și `luna test` o acordă. Vezi [Rulează cod înainte de compilare](build-script.md).

## Offline și sigur

`--offline`, sau `LUNA_OFFLINE=1`, nu atinge niciodată rețeaua: un fișier care nu este în cache-ul luna este eroarea `E1207`. Descărcările folosesc doar HTTPS, iar o gazdă care servește alți octeți decât cei fixați în lock este eroarea `E1203`, niciodată o actualizare.

Cache-ul este privat utilizatorului său: luna are încredere în cheia `deps.key` și în arborii din el, deci trebuie să fie ai dumneavoastră (o cheie cu permisiuni de grup sau altora, o legătură sau un director în care poate scrie oricine este eroarea `E1215`). Un cache restaurat dintr-un job în care nu aveți încredere și partajat cu build-urile este o decizie de a avea încredere în el.

## Vezi și

- [Configurează un proiect](config.md): celelalte setări din `Luna.toml`.
- [Comanda luna](../reference/cli.md): `luna add` și `luna tidy`.
- [Luna.toml](../reference/toml.md): tabelul `[dependencies]`.
