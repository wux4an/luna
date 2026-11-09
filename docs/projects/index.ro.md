---
title: Construiește un program real
order: 30
---

# Construiește un program real

Fiecare proiect din această secțiune este un program complet. Fiecare combină mai multe module standard, își testează codul și construiește un binar.

1. [O comandă de sarcini](todo.md) păstrează o listă într-un fișier. Folosește [`@std.cli`], [`@std.fs`] și [`@std.json`], iar pentru stocare are un test.
2. [Un scurtător de linkuri](shortener.md) este un server web cu o bază de date. Folosește [`@std.http`] și [`@std.sql`]. Testele lui rulează fără rețea, iar el se construiește pentru un server arm64.
3. [Un rezumat al jurnalului](digest.md) este un script care citește un jurnal de acces web și scrie un raport. Folosește [`@std.regex`], [`@std.datetime`], [`@std.csv`] și [`@std.template`], și nu are nevoie de un proiect.

Parcurge întâi [Primul tău proiect](../start/project.md). Proiectele folosesc `luna init`, `luna run`, `luna test` și `luna build` fără să le explice.
