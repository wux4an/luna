---
title: Per què el hello world és petit
order: 20
---

# Per què el hello world és petit

Un programa que imprimeix una línia es converteix en un binari d'uns 266 KB. Aquest fitxer s'executa en qualsevol màquina x86_64 Linux, sense cap altra cosa instal·lada. Aquesta pàgina mostra on van els bytes. [Executar i compilar](../concepts/runtime.md) explica el disseny que hi ha darrere.

## Les mides

El projecte de [El teu primer projecte](../start/project.md) es compila a aquestes mides:

| Mode | Bytes |
|---|---|
| `-O speed` (el per defecte) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` estalvia 36,960 bytes. `-O debug` manté el codi que els altres dos modes descarten, i la informació de depuració.

## On van els bytes

`luna readelf -S` llista les seccions d'un binari. Filtra les dues més grans:

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

La columna `Size` dona la mida en hexadecimal. `03239b` són 205,723 bytes de codi, i `00867c` són 34,428 bytes de dades de només lectura.

El codi és la màquina virtual de Lua, i les funcions de C que crida: formatació de cadenes, reserva de memòria i les parts de la biblioteca de C que fa servir Lua. El teu programa només afegeix el seu bytecode, que és petit. La major part del binari és igual per a cada programa de Lua.

## Per què no hi ha res més

Quatre decisions mantenen el binari petit:

- **Enllaç estàtic.** El binari conté la seva biblioteca de C. No necessita carregador dinàmic ni biblioteca compartida, de manera que el fitxer ELF no té entrada d'intèrpret. Ho pots comprovar amb `luna readelf -l dist/hello`, que no llista cap capçalera `INTERP`.
- **Bytecode.** El programa es compila abans de la compilació, i el binari només conté el bytecode, no un analitzador.
- **Només els mòduls estàndard que el programa requereix.** Un programa sense cap `require` d'un mòdul estàndard no n'obté cap.
- **Optimització de mida a petició.** `-O size` fa el codi més petit, a costa de la velocitat.

## On creix la mida

Cada mòdul estàndard que fa servir un programa hi afegeix el seu codi. El [recurtador d'enllaços](../projects/shortener.md) fa servir HTTP, una base de dades i un generador aleatori, i el seu binari ocupa 4.4 MB. La diferència són els mòduls, no el programa.

Vegeu també: [Un sol binari](../concepts/binary.md) per al que conté l'executable `luna` en si.
