---
title: Valori implicite sigure
order: 70
---

# Valori implicite sigure

Biblioteca standard alege comportamentul sigur când nu spui altfel. Fiecare valoare implicită apără împotriva unei erori frecvente: date pierdute, memorie consumată de intrări ostile sau un program care așteaptă la nesfârșit. Poți schimba majoritatea cu o opțiune, iar fiecare modul spune asta pe pagina lui. O schimbare în cod se vede, deci un cititor vede decizia.

## Refuză o ștergere fără condiție

[`@std.sql`] refuză să șteargă sau să actualizeze un tabel întreg din greșeală. O ștergere cere o condiție, sau `all_rows()` explicit pentru tot tabelul:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Scrie fișierele dintr-o dată

`write` din [`@std.fs`] cu `atomic = true` scrie un fișier temporar și îl redenumește peste cel vechi. Un cititor vede fie fișierul vechi, fie înlocuirea completă. Nu vede niciodată jumătate din înlocuire, chiar dacă programul se oprește la mijloc.

## Limitează ce produce decompresia

[`@std.compress`] oprește decompresia la 64 MiB, dacă nu dai `max`. Un fișier comprimat mic poate să se extindă la gigaocteți. Limita împiedică un asemenea fișier să consume toată memoria.

## Limitează ce poate trimite o cerere

[`@std.http.server`] citește cel mult 64 KiB de antete de cerere și un corp de cerere de cel mult 4 MiB. Setează `body_limit` în `server.app` ca să schimbi limita corpului.

[`@std.net`] oprește o linie mai lungă de 64 KiB și returnează codul `too_long` în loc să citească mai departe.

## Oprește o expresie regulată care revine prea mult

Cu `match_limit` setat, [`@std.regex`] oprește o potrivire care cere prea multă muncă și returnează codul `limit`. Setează-l când șablonul rulează pe text din afară.

## Așteaptă o bază de date blocată, apoi eșuează

[`@std.sqlite`] activează cheile străine și jurnalul write-ahead și așteaptă până la 5 secunde o blocare înainte să eșueze. Opțiunea `untrusted` limitează ce poate face SQL. Folosește-o pentru SQL sau pentru un fișier de bază de date care vine de altundeva.

## Verifică certificatele implicit

[`@std.tls`] verifică fiecare certificat și fiecare nume față de rădăcinile de încredere ale sistemului. Opțiunea `insecure = true` sare peste verificări, iar programul scrie atunci un avertisment pe stderr.

## Rulează programe fără un shell

[`@std.process`] rulează un program dintr-o listă de argumente. Nu trece niciodată argumentele printr-un shell, deci un nume de fișier cu spațiu sau punct și virgulă nu poate rula o altă comandă. Opțiunea `timeout` oprește programul și toate programele pe care le-a pornit.

## Păstrează arhivele în directorul lor

[`@std.archive`] refuză să extragă o intrare a cărei cale iese din directorul de destinație, prin `..` sau printr-un link.

## De ce valorile implicite protejează

Alternativa este un API care funcționează până când intrarea este neobișnuită și apoi eșuează într-un fel la care nu te-ai gândit. Valorile implicite ale lunii eșuează devreme și spun de ce, cu un cod pe care îl poți verifica. Slăbești o valoare implicită scriind o opțiune, iar opțiunea rămâne în cod pentru următorul cititor.

Vezi și: [Coduri de eroare](errors.md) pentru codurile pe care le returnează aceste limite și [Biblioteca standard](std.md) pentru convenția pe care o urmează.
