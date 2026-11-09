---
title: De ce hello world este mic
order: 20
---

# De ce hello world este mic

Un program care afișează o linie devine un binar de aproximativ 266 KB. Acel fișier rulează pe orice mașină Linux x86_64, fără să fie instalat altceva. Această pagină arată unde se duc octeții. [Rulare și construire](../concepts/runtime.md) explică designul din spatele lor.

## Dimensiunile

Proiectul din [Primul tău proiect](../start/project.md) se construiește la aceste dimensiuni:

| Mod | Octeți |
|---|---|
| `-O speed` (implicit) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` economisește 36,960 de octeți. `-O debug` păstrează codul pe care celelalte două moduri îl elimină, plus informațiile de depanare.

## Unde se duc octeții

`luna readelf -S` listează secțiunile unui binar. Filtrează-le pentru cele mai mari două:

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

Coloana `Size` dă dimensiunea în hexazecimal. `03239b` înseamnă 205,723 de octeți de cod, iar `00867c` înseamnă 34,428 de octeți de date doar pentru citire.

Codul este mașina virtuală Lua și funcțiile C pe care le apelează: formatarea șirurilor, alocarea memoriei și părțile bibliotecii C pe care le folosește Lua. Programul tău adaugă doar bytecode-ul său, care este mic. Cea mai mare parte a binarului este la fel pentru fiecare program Lua.

## De ce nu există altceva în el

Patru alegeri păstrează binarul mic:

- **Linkare statică.** Binarul conține biblioteca lui C. Nu are nevoie de încărcător dinamic și de bibliotecă partajată, deci fișierul ELF nu are intrare de interpretor. Poți verifica asta cu `luna readelf -l dist/hello`, care nu listează niciun antet `INTERP`.
- **Bytecode.** Programul este compilat înainte de construire, iar binarul conține doar bytecode-ul, nu un parser.
- **Doar modulele standard pe care le cere programul.** Un program fără `require` al unui modul standard nu primește niciunul.
- **Optimizarea dimensiunii la cerere.** `-O size` face codul mai mic, cu un cost în viteză.

## Unde crește dimensiunea

Fiecare modul standard pe care îl folosește un program adaugă codul lui. [Scurtătorul de linkuri](../projects/shortener.md) folosește HTTP, o bază de date și un generator aleator, iar binarul lui are 4.4 MB. Diferența vine din module, nu din program.

Vezi și: [Un singur binar](../concepts/binary.md) pentru ce conține chiar executabilul `luna`.
