---
title: Ținte
order: 80
---

# Ținte

O țintă este platforma pe care rulează un binar. O numești cu `-t`, în forma `os/arch`: `linux/amd64`, `linux/arm64` sau `linux/rv64`. Luna traduce fiecare nume în triplul pe care îl folosește compilatorul. `amd64` înseamnă `x86_64`, `arm64` înseamnă `aarch64`, iar `rv64` înseamnă `riscv64`. Un nume fără OS, cum ar fi `-t arm64`, înseamnă Linux.

| Țintă | Triplu | Procesor |
|---|---|---|
| `linux/amd64` | `x86_64-linux-musl` | Intel și AMD pe 64 de biți |
| `linux/arm64` | `aarch64-linux-musl` | ARM pe 64 de biți |
| `linux/rv64` | `riscv64-linux-musl` | RISC-V pe 64 de biți |

Windows, macOS și WebAssembly sunt planificate. Dacă numești una acum, eșuează cu o eroare. Pentru macOS, eroarea este `E0403: macos/arm64: operating system not supported yet`.

## Binare Linux statice

Fiecare țintă Linux folosește musl, o bibliotecă C mică, iar fiecare binar este static. Un binar își poartă propria bibliotecă C, deci nu are nevoie de `libc.so` sau de un încărcător dinamic pe mașina unde rulează. Alternativa, legarea la biblioteca C a sistemului, funcționează doar pe mașini cu o versiune potrivită. Luna a ales binare statice, ca un binar construit o singură dată să ruleze pe orice mașină Linux cu același procesor.

## Un pachet pentru fiecare țintă

O țintă are nevoie de pachetul ei: biblioteca C, anteturile și bibliotecile de runtime pentru acel procesor. Pachetul pentru `x86_64` vine cu construirea implicită. Pentru celelalte, construiește pachetul o singură dată. [Instalează luna](../start/install.md) listează comenzile.

Luna acceptă doar ținte pe 64 de biți cu octeți în ordinea little-endian. Bytecode-ul Lua 5.1 depinde de dimensiunea numerelor și de ordinea octeților, deci cele trei ținte Linux sunt cele care se potrivesc.

## Binare reproductibile

Luna dă aceiași octeți pentru aceleași surse. Numele fișierelor dintr-un binar sunt relative la rădăcina proiectului, iar niciun timp sau cale de construire nu intră în el. Construiește o copie a unui proiect în alt director și compară cele două binare:

```sh
cp -r hello ../hello-copy
(cd ../hello-copy && luna build)
cmp dist/hello ../hello-copy/dist/hello && echo "the same bytes"
```

```text
the same bytes
```

Binarele reproductibile te lasă să verifici ce livrezi. Construiește proiectul tu și compară octeții cu fișierul pe care l-ai primit.

## Mai multe ținte deodată

Dă `-t` de mai multe ori ca să construiești pentru mai multe ținte într-o singură comandă. Fiecare binar își ia numele din țintă:

```sh
luna build -t linux/amd64 -t linux/arm64
```

```text
built dist/hello-linux-amd64 (linux/amd64, speed) 266 KB in 0.3 s
  lua: src/main.lua + 1 module
built dist/hello-linux-arm64 (linux/arm64, speed) 270 KB in 0.4 s
  lua: src/main.lua + 1 module
```

Cu `-o`, poți numi o singură țintă, pentru că un fișier nu poate conține mai multe programe. Comanda se oprește atunci cu o eroare. [Primul tău proiect](../start/project.md) construiește câte o țintă pe rând.

## Dimensiunile diferă în funcție de procesor

Același proiect mic se construiește în dimensiuni diferite pentru fiecare țintă. Măsurat aici cu modul implicit `-O speed`, proiectul din [Primul tău proiect](../start/project.md) dă 266 KB pentru `linux/amd64`, 270 KB pentru `linux/arm64` și 221 KB pentru `linux/rv64`. Modurile `-O` schimbă dimensiunea pe fiecare țintă, după cum arată [Rulare și construire](runtime.md).

Vezi și: [Instalează luna](../start/install.md) pentru pachetele de ținte și [referința țintelor](../reference/targets.md) pentru tabelul modurilor `-O`.
