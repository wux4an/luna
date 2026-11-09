---
title: Proiecte și rădăcini
order: 30
---

# Proiecte și rădăcini

Un proiect este un director cu un fișier `Luna.toml`. Rădăcina lui este cel mai apropiat director cu acest fișier, căutând în sus de la directorul punctului de intrare. Dacă nu există un asemenea fișier deasupra punctului de intrare, rădăcina este chiar directorul punctului de intrare.

Rădăcina decide trei lucruri: unde caută luna modulele tale, ce setări se aplică și cum apar numele fișierelor în mesaje.

## Găsirea rădăcinii

Luna găsește rădăcina pornind de la punctul de intrare, nu de la directorul de lucru. Deci `luna run` dă același rezultat din rădăcina proiectului și din orice director aflat în el. Într-un proiect creat cu `luna init`, punctul de intrare este `src/main.lua`. Iată o eroare din `src/greet.lua`, rulată din rădăcină:

```sh
luna run
```

```text
error[E0299]: no name given
  --> src/greet.lua:4
   |
 4 |   error("no name given")
   |   ^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: `luna --explain E0299`
stack traceback:
	[C]: in function 'error'
	src/greet.lua:4: in function 'hello'
	src/main.lua:2: in main chunk
```

Rulează-l din `src` cu `cd src && luna run`, iar mesajul numește același fișier: `src/greet.lua:4`.

## Găsirea modulelor

`luna run` caută un modul în două locuri: directorul punctului de intrare și directorul lui `lib/`. Un nume cu punct este o cale de directoare, deci `require("util.text")` încarcă `util/text.lua`. Căile de căutare vin din punctul de intrare, nu din directorul de lucru.

`luna test` adaugă directorul punctului de intrare la calea de căutare a fiecărui fișier de test. De aceea un test din `tests/` poate face `require("greet")` și încarcă `src/greet.lua`.

## De ce numele fișierelor sunt relative la rădăcină

Un mesaj numește un fișier ca `src/greet.lua`, relativ la rădăcină, și nu ca cale absolută. De două lucruri depinde acest lucru:

- Același text de eroare apare din orice director. Editorul tău, terminalul și un job de integrare continuă văd același mesaj.
- `luna build` scrie numele fișierelor în binar. Pentru că numele sunt relative la rădăcină, două copii ale aceluiași proiect în directoare diferite dau aceiași octeți. [Un singur binar](binary.md) explică de ce contează.

Alternativa este calea completă dată de sistemul de operare. Este mai exactă, dar se schimbă în funcție de directorul în care se află proiectul.

## Setări

Luna citește setările din `Luna.toml` din rădăcină. Fiecare secțiune a acestui fișier are propria intrare în [referință](../reference/toml.md).

Vezi și: [Primul tău proiect](../start/project.md) pentru fișierele pe care le scrie `luna init`.
