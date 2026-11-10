---
title: Un tur al Lua
order: 20
---

# Un tur al Lua

Acest tur predă tot limbajul Lua 5.1 pe care îl rulează luna. Este pentru cititorii care cunosc alt limbaj de programare și n-au folosit până acum Lua. Până la final poți citi și scrie orice program Lua 5.1 și știi cum se comportă fiecare funcționalitate.

Fiecare pagină are exemple scurte, cu rezultatele arătate. Rulează-le, schimbă-le și vezi ce se întâmplă. Fiecare pagină se înțelege singură, deci le poți citi în orice ordine, dar ordinea de mai jos pornește de la bazele limbajului.

Luna rulează Lua 5.1. Versiunile mai noi de Lua adaugă funcționalități pe care Lua 5.1 nu le are, deci codul scris pentru ele poate să nu ruleze aici. Pagina [Capcanele Lua 5.1](gotchas.md) listează diferențele care surprind cel mai mult pe oameni.

Ca să rulezi un exemplu, salvează-l într-un fișier și dă fișierul lui `luna run`:

```sh
luna run example.lua
```

Paginile vin în această ordine:

1. [Valori și tipuri](values.md)
2. [Variabile, domeniu și operatori](variables.md)
3. [Tabele](tables.md)
4. [Funcții](functions.md)
5. [Controlul fluxului](control.md)
6. [Șiruri și tipare](strings.md)
7. [Erori](errors.md)
8. [Module și require](modules.md)
9. [Metatabele și obiectele](objects.md)
10. [Corutine](coroutines.md)
11. [Capcanele Lua 5.1](gotchas.md)

Comanda `luna --tour` servește documentația luna, inclusiv acest tur, pe computerul tău.

Urmează: [Valori și tipuri](values.md).
