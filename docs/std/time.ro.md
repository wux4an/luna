---
title: Date și timp
order: 50
---

# Date și timp

Aceste module citesc și scriu date și ore, le convertesc între fusuri orare și măsoară durate.

| Modul | Pentru ce este |
|---|---|
| [`@std.datetime`] | Date, ore și fusuri orare din baza de date IANA pe care o include luna. |
| [`@std.time`] | Ora curentă, ceasul monoton, durate și somnul. |

Folosește [`@std.datetime`] pentru lucrul cu calendarul, de exemplu ca să adaugi zile sau să convertești o oră într-un alt fus. Folosește [`@std.time`] pentru ceasul unui program, de exemplu timpul pe care îl ia o sarcină.

## Vezi și

- [Lucrează cu date și fusuri orare](../guides/dates.md): datele în practică.
