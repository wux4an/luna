---
title: Biblioteca standard
order: 40
---

# Biblioteca standard

`@std` este biblioteca standard a lunii. Are module pentru fișiere, procese, text și formate de date, timp, rețea, HTTP, baze de date, concurență, criptografie și programe din linia de comandă. Încarci un modul cu `require("@std.json")`. Aliasul `std.json` încarcă aceeași tabelă, deci ambele nume funcționează.

Trei decizii modelează biblioteca, iar restul paginii le explică.

## O singură convenție pentru erori

O funcție care poate eșua dintr-un motiv obișnuit returnează trei valori: `nil`, un mesaj pentru oameni și un cod pentru programe. Codul este un șir scurt care nu își schimbă niciodată sensul. Programul tău se ramifică după cod, iar mesajul îl arată ție sau persoanei care rulează programul:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

Codurile pe care le returnează modulele vin dintr-o singură listă. Cele mai frecvente sunt acestea:

| Cod | Înseamnă |
|---|---|
| `not_found` | Un fișier, un director, un program sau un proces nu există. |
| `exists` | Lucrul pe care l-ai cerut să îl creezi există deja. |
| `permission` | Sistemul nu permite operația. |
| `invalid` | Intrarea este malformată, de exemplu un text JSON sau o dată. |
| `timeout` | A fost atinsă o limită de timp. |
| `limit` | Intrarea sau ieșirea a depășit o limită pe care o impune funcția. |
| `closed` | Intrarea s-a terminat înainte ca funcția să aibă ce îi trebuie. |
| `io` | Orice altă eroare de la sistem. |

Un argument greșit este o eroare în programul tău, nu o situație de tratat. O funcție cu un argument greșit, de exemplu un număr acolo unde trebuie o cale, ridică o eroare la apel. Eroarea numește linia apelantului.

Iteratorii urmează aceeași regulă. Un iterator care nu poate returna `nil` fără să își încheie bucla dă eroarea ca element. Fiecare modul spune cum își raportează erorile iteratorii.

## Fiecare modul își documentează funcțiile cu exemple

Fiecare funcție din `@std` are o intrare de referință cu un exemplu, iar fiecare exemplu rulează ca test. Testele verifică documentația la fel ca și codul: când un exemplu nu mai este adevărat, testul lui eșuează. Citește o intrare în terminal cu `luna doc @std.json.decode`.

## În binar intră doar ce folosești

Un binar conține modulele standard pe care le cere programul său și niciunul în plus. Luna le listează în raportul de construire, după cum arată [O comandă de sarcini](../projects/todo.md). Un modul aduce cu el modulele de care depinde, deci raportul poate lista mai multe decât numește programul.

Unele module sunt mixte: o API Lua peste un nucleu nativ scris în C. Vezi doar API-ul Lua. Nucleul C este legat în binar atunci când un modul îl cere și este compilat pentru fiecare țintă.

## De ce o singură convenție

Fiecare modul eșuează în același fel, deci înveți convenția o singură dată. Alternativa este ca fiecare modul să inventeze propriile erori, cu excepții în unele locuri și `nil` în altele. Atunci trebuie să citești sursa fiecărui modul ca să știi ce se poate întâmpla. Cu o singură convenție, `assert` transformă orice eșec într-o eroare când nu vrei să îl tratezi, după cum arată [Erorile](../tour/errors.md).

Vezi și: [Coduri de eroare](errors.md) pentru codurile pe care le afișează luna și [biblioteca standard](../std/index.md) pentru fiecare modul.
