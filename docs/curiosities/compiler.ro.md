---
title: Un compilator C în interior
order: 30
---

# Un compilator C în interior

`luna cc` este un compilator C complet, iar `luna c++` este un compilator C++ complet. Amândoi sunt Clang. Linkerul este LLD. Ambele se află în executabilul `luna`, deci rulează cu un mediu gol și nu au nevoie de `PATH`:

```sh
env -i luna cc hello.c -o hello
env -i ./hello
```

```text
Hello from C
```

Versiunile sunt cele cu care a fost construită luna:

```sh
luna cc --version
luna ld.lld --version
```

```text
Alpine clang version 22.1.3
LLD 22.1.3 (compatible with GNU linkers)
```

Linia Clang spune `Alpine` pentru că acel compilator este construit din sursele LLVM ale Alpine Linux. Luna fixează versiunea exactă în `scripts/alpine.lock`.

## Cum rulează piesele

Driverul Clang lucrează în doi pași. Transformă steagurile tale într-o listă de sarcini, apoi rulează fiecare sarcină. Luna păstrează ambii pași în interiorul ei:

- **Sarcinile de compilare** rulează din nou luna, cu un steag care îi spune să compileze un singur fișier. O eroare la compilare oprește doar acea sarcină, iar fiecare sarcină pornește cu starea globală curată, ca un Clang separat.
- **Sarcina de linkare** rulează LLD, care de asemenea se află în luna.

Compilatorul nu rulează niciun program în afară de el însuși. Aceasta este regula care face posibil [un singur binar](../concepts/binary.md): nimic de pe mașina ta nu este apelat.

## Valorile implicite stau într-un fișier

Valorile implicite pentru fiecare țintă sunt într-un fișier de configurare Clang, `luna.cfg`, în pachetul țintei. Calea lui apare în rezultatul lui `luna cc --version`. Pentru `x86_64`, setează sysroot-ul, care conține biblioteca C și anteturile ei. Alege compiler-rt și libunwind ca biblioteci de runtime, libc++ ca bibliotecă C++, LLD ca linker și linkarea statică. Poți citi fișierul ca să vezi exact ce folosește o construire.

## Celelalte unelte

Luna conține și uneltele LLVM care merg cu un compilator, cu aceleași argumente ca programele lor originale:

- `ar` face biblioteci statice, iar `ranlib` le indexează.
- `nm` listează simbolurile unui fișier obiect.
- `objcopy` și `strip` modifică fișierele obiect.
- `readelf` arată structura unui fișier ELF, de exemplu `luna readelf -h dist/hello`.

## Ce nu poate face un binar static

Un binar static nu are încărcător dinamic, deci unii sanitizatori nu pot rula în el. Luna îi refuză când îi ceri:

```text
luna: error: -fsanitize=address is not supported in static binaries: its runtime needs the dynamic loader.
```

Sanitizatorul pentru comportament nedefinit, `-fsanitize=undefined`, funcționează, la fel și acoperirea și opțiunile de profilare.

Vezi și: [Auto-compilarea](selfhosting.md), unde compilatorul se construiește singur.
