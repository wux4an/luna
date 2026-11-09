---
title: Rulează sarcinile unui proiect
order: 80
---

# Rulează sarcinile unui proiect

Un proiect repetă unele lucrări: generarea unui fișier, verificarea tuturor lucrurilor înainte de un commit, construirea versiunii finale. Dă fiecărei lucrări un nume în `Luna.toml` și rulează-o cu `luna task <nume>`. Luna rulează sarcinile una câte una, fără shell, la fel pe orice sistem. Acest ghid arată cum declari sarcini, cum le legi între ele, cum le dai argumente și cum citești un eșec.

## Declară o sarcină

O sarcină este un tabel sub `[tasks]`, iar cheia lui este numele ei. O sarcină rulează un fișier Lua cu `script`, sau chiar luna cu `luna`:

```toml
[tasks.gen]
desc = "Write build/version.txt"
script = "scripts/gen.lua"

[tasks.test]
desc = "Run the tests"
luna = ["test"]
```

`luna = ["test"]` rulează `luna test`. `script = "scripts/gen.lua"` rulează `luna run scripts/gen.lua`, din rădăcina proiectului, deci scriptul vede aceleași module ca propriul tău `luna run`. O sarcină are cel mult una dintre cheile `script` și `luna`.

Rulează `luna task` fără nume ca să listezi sarcinile, sortate după nume. Lista arată `desc` a fiecăreia:

```sh
luna task
```

```text
gen   Write build/version.txt
test  Run the tests
```

Rulează o sarcină după numele ei:

```sh
luna task gen
```

```text
▸ gen
```

Luna afișează antetul `▸ gen` pe stderr înaintea fiecărei sarcini. Sarcina folosește intrarea și ieșirea terminalului. Un nume folosește litere mici și cifre, cu `_`, `:` și `-` după primul caracter, și cel mult 64 de caractere: `db:seed` și `gen-docs` sunt nume valide. Un `desc` este o singură linie de text, fără caractere de control.

## Rulează întâi alte sarcini

`depends` listează sarcinile care rulează înaintea acesteia, în ordinea scrisă. O sarcină care are doar `depends` este un grup: ea însăși nu rulează nimic.

```toml
[tasks.check]
desc = "Generate, then test"
depends = ["gen", "test"]
```

Fiecare sarcină rulează o singură dată, chiar dacă mai multe depind de ea. Folosește `--dry-run` ca să vezi ordinea fără să rulezi nimic:

```sh
luna task check --dry-run
```

```text
gen
test
check
```

Un grup își afișează antetul când îi vine rândul, după `depends`. În exemplu, `check` își afișează antetul ultimul.

## Rulează mai multe sarcini

Dă mai multe nume ca să le rulezi în ordinea dată. O sarcină deja făcută în același apel nu rulează din nou, deci `luna task gen check` rulează `gen` o singură dată:

```sh
luna task gen check
```

## Dă argumente unei sarcini

Pune argumentele după `--`. Ele merg la singura sarcină pe care ai numit-o, niciodată la `depends` ale ei:

```sh
luna task gen -- --fast
```

O sarcină `script` le citește în `arg` și `...`. O sarcină `luna` le primește după propriile argumente, deci `luna task test -- --filter fs` rulează `luna test --filter fs`. Argumentele de după `--` cer exact un nume de sarcină (un nume repetat se numără o dată), iar sarcina aceea trebuie să ruleze un `script` sau `luna`, nu doar să grupeze altele. Altfel luna afișează o eroare de utilizare și iese cu `2`.

## Setează mediul

`env` adaugă variabile la mediul sarcinii. Luna setează `LUNA_TASK` la numele sarcinii pentru fiecare sarcină, deci un script poate afla cum a fost pornit:

```toml
[tasks.release]
desc = "Binaries for two targets"
depends = ["check"]
luna = ["build", "-t", "linux/amd64", "-t", "linux/arm64"]
env = { DEMO_RELEASE = "1" }
```

Un script citește variabila cu [`env.get`]:

```lua no-run
local env = require("@std.env")

print(env.get("LUNA_TASK")) --> "gen"
```

Sarcina vede și variabilele procesului care a pornit `luna task`. O sarcină nu poate rula un program al sistemului. Dacă o lucrare are nevoie de unul, pornește-l dintr-un `script` cu [`@std.process`]. Luna setează și `LUNA_TASK_STACK` cu sarcinile care rulează, fiecare cu rădăcina proiectului său, iar `env` nu o poate schimba, nici pe `LUNA_TASK`. O sarcină care pornește din nou `luna task` nu poate ajunge la o sarcină a aceluiași proiect care rulează deja: luna o refuză cu `E1002` și arată drumul. Aceasta protejează de recursivitatea accidentală, prin luna și `Luna.toml`; un script care șterge variabila (cu `env` sau `clear_env` pentru programul pe care îl pornește) rămâne pe cont propriu.

## Citește un eșec

Prima sarcină care eșuează oprește rularea. Luna afișează eroarea `E1007` și iese cu codul de ieșire al sarcinii înseși, deci un script sau un job de CI vede același număr:

```sh
luna task check
echo "exit code: $?"
```

```text
▸ gen
error[E1007]: task gen failed: exited with code 3
   = note: `luna --explain E1007`
exit code: 3
```

O sarcină omorâtă de un semnal încheie rularea cu `128` plus numărul semnalului. Aceste erori au și ele un cod:

| Cod | Problemă |
|---|---|
| `E1001` | Un nume nu este o sarcină. Mesajul sugerează cel mai apropiat nume. |
| `E1002` | Sarcinile depind una de alta în cerc. Mesajul arată cercul întreg. Este și eroarea unei sarcini care pornește din nou `luna task` și ar ajunge la o sarcină care rulează deja. |
| `E1003` | `depends` numește o sarcină care nu există. |
| `E1004` | Fișierul din `script` nu există când sarcina urmează să ruleze. |
| `E1005` | O sarcină are și `script`, și `luna`. |
| `E1006` | O sarcină nu are nimic de rulat și niciun `depends`. |
| `E1007` | O sarcină a eșuat. |
| `E1008` | Un nume nu respectă modelul. |

Luna verifică tot tabelul `[tasks]` când încarcă `Luna.toml`, pentru orice comandă. O greșeală de scriere în `depends` sau un cerc este o eroare înainte să ruleze vreo sarcină. O sarcină anterioară poate crea un fișier de `script`, deci un fișier lipsă este o eroare doar când sarcina lui urmează să ruleze.

## Oprește cu Ctrl-C

Apasă Ctrl-C ca să oprești o sarcină. Luna trimite semnalul sarcinii și la tot ce a pornit ea, iar sarcinile următoare nu rulează. `luna task` se încheie cu același semnal, deci un shell arată codul de ieșire `130` pentru Ctrl-C. O sarcină poate citi tastatura sau schimba modul terminalului: luna îi dă terminalul cât rulează.

## Pornește de la un proiect nou

`luna init` scrie o sarcină `check` cu părțile `fmt`, `lint` și `test`. Rulează `luna task check` înainte de un commit ca să verifici formatul, lint-urile și testele cu o singură comandă.

## Vezi și

- [Luna.toml](../reference/toml.md): cheile din `[tasks]`, cu tipurile și regulile lor.
- [Comanda luna](../reference/cli.md): opțiunile lui `luna task`.
- [Configurează un proiect](config.md): celelalte setări din `Luna.toml`.
