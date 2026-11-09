---
title: Construirea programelor
order: 110
---

# Construirea programelor

Aceste module te ajută să construiești programe complete: linia lor de comandă, ieșirea lor, traducerile lor, testele, benchmark-urile și fișierele lor.

| Modul | Pentru ce este |
|---|---|
| [`@std.cli`] | Programe de linie de comandă cu opțiuni, comenzi, ajutor și întrebări. |
| [`@std.log`] | Jurnale cu niveluri și câmpuri, ca text sau JSON. |
| [`@std.color`] | Culori și stiluri pentru ieșirea din terminal. |
| [`@std.tty`] | Terminale: cursorul, dimensiunea ecranului și tastele pe care le apasă o persoană. |
| [`@std.i18n`] | Mesaje traduse, cu formele de plural ale fiecărei limbi. |
| [`@std.test`] | Teste cu grupuri, cazuri, snapshot-uri, spioni și timp fals. |
| [`@std.bench`] | Benchmark-uri care raportează timpul și ritmul fiecărei funcții. |
| [`@std.embed`] | Fișiere pe care `luna build` le pune în interiorul unui binar. |
| [`@std.cc`] | Rulează compilatoarele C și C++ ale lui luna dintr-un script, sub `luna run`. |

## Vezi și

- [Scrie o aplicație de linie de comandă](../guides/commands.md): `@std.cli` în practică.
- [Organizează și filtrează testele](../guides/tests.md): `@std.test` în practică.
- [Traduce un program](../guides/translate.md): `@std.i18n` în practică.
