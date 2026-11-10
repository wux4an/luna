---
title: Perché hello world è piccolo
order: 20
---

# Perché hello world è piccolo

Un programma che stampa una riga diventa un binario di circa 266 KB. Quel file gira su qualsiasi macchina Linux x86_64, senza nient'altro installato. Questa pagina mostra dove finiscono i byte. [Esecuzione e compilazione](../concepts/runtime.md) spiega il design che sta dietro.

## Le dimensioni

Il progetto di [Il tuo primo progetto](../start/project.md) si compila in queste dimensioni:

| Modalità | Byte |
|---|---|
| `-O speed` (default) | 272,152 |
| `-O size` | 235,192 |
| `-O debug` | 1,174,992 |

`-O size` risparmia 36,960 byte. `-O debug` conserva il codice che le altre due modalità eliminano, e le informazioni di debug.

## Dove finiscono i byte

`luna readelf -S` elenca le sezioni di un binario. Filtralo per le due più grandi:

```sh
luna readelf -S dist/hello | grep -E "\.rodata|\.text"
```

```text
  [ 2] .rodata           PROGBITS        0000000000200260 000260 00867c 00 AMS  0   0 32
  [ 5] .text             PROGBITS        000000000020fdc0 00edc0 03239b 00  AX  0   0 64
```

La colonna `Size` dà la dimensione in esadecimale. `03239b` sono 205,723 byte di codice, e `00867c` sono 34,428 byte di dati di sola lettura.

Il codice è la macchina virtuale Lua, e le funzioni C che essa chiama: formattazione delle stringhe, allocazione della memoria e le parti della libreria C che Lua usa. Il tuo programma aggiunge solo il suo bytecode, che è piccolo. La maggior parte del binario è uguale per ogni programma Lua.

## Perché non c'è altro

Quattro scelte mantengono piccolo il binario:

- **Collegamento statico.** Il binario contiene la sua libreria C. Non ha bisogno di un caricatore dinamico né di una libreria condivisa, quindi il file ELF non ha una voce di interprete. Puoi verificarlo con `luna readelf -l dist/hello`, che non elenca nessuna intestazione `INTERP`.
- **Bytecode.** Il programma viene compilato prima della compilazione, e il binario contiene solo il bytecode, non un parser.
- **Solo i moduli standard che il programma richiede.** Un programma senza un `require` di un modulo standard non ne riceve nessuno.
- **Ottimizzazione della dimensione su richiesta.** `-O size` rende il codice più piccolo, al costo di un po' di velocità.

## Dove la dimensione cresce

Ogni modulo standard che un programma usa aggiunge il suo codice. Lo [accorciatore di link](../projects/shortener.md) usa HTTP, un database e un generatore casuale, e il suo binario è di 4.4 MB. La differenza dipende dai moduli, non dal programma.

Vedi anche: [Un solo binario](../concepts/binary.md) per ciò che contiene l'eseguibile `luna` stesso.
