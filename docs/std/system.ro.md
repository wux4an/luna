---
title: Fișiere și sistemul
order: 10
---

# Fișiere și sistemul

Aceste module lucrează cu căile, fișierele, mediul și procesele mașinii. Sunt cele de care are nevoie un program mai întâi: majoritatea uneltelor de linie de comandă le folosesc pe toate.

| Modul | Pentru ce este |
|---|---|
| [`@std.path`] | Unește, împarte și curăță căi ca text. Nu citește discul. |
| [`@std.fs`] | Citește, scrie, listează, copiază și urmărește fișiere și directoare. |
| [`@std.env`] | Citește și setează variabile de mediu, și găsește directoarele de acasă, cache, configurare și temporare. |
| [`@std.process`] | Rulează alte programe, citește ieșirea lor și vorbește cu ele cât rulează. |
| [`@std.time`] | Ora curentă, ceasul monoton, durate și somnul. |
| [`@std.signal`] | Tratează semnalele pe care le trimite sistemul, precum `INT` de la Ctrl-C. |
| [`@std.tty`] | Terminale: culori, cursorul, dimensiunea ecranului și tastele pe care le apasă o persoană. |

Fiecare funcție care poate eșua întoarce `nil`, un mesaj și un cod. [`fs.exists`] urmează linkurile, deci întoarce false pentru un link stricat.

## Vezi și

- [Citește, scrie și urmărește fișiere](../guides/files.md): fișierele în practică.
- [Rulează alte programe](../guides/processes.md): procesele în practică.
- [Repornește la fiecare salvare](../guides/watch.md): urmăritorul lui `luna run --watch`.
