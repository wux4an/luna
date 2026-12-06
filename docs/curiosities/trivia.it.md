---
title: Piccoli fatti
order: 50
---

# Piccoli fatti

Questi fatti sono piccoli, e ciascuno è vero per luna oggi. Sono raccolti qui perché tu possa trovarli quando ti servono.

## La versione

`luna --version` stampa `luna 0.1.0 creciente (3f9c2a1)`: la versione a cui si lavora, `creciente` (crescente, come la luna) per una build di un commit che non è una release, e il commit. Una release stampa solo `luna 0.1.0 (3f9c2a1)`. `luna version` stampa la stessa riga e `luna version --verbose` tutti i campi: il commit, le versioni di Lua e di LLVM, il target e l'API del backend (l'interfaccia tra i due livelli di luna).

## Nomi degli strumenti

Un collegamento simbolico chiamato `cc`, `c++`, `ar`, `ranlib`, `objcopy`, `strip`, `nm` o `readelf` fa agire luna come quello strumento. Il collegamento basta. Luna trova i propri file a partire dalla sua posizione reale, quindi il collegamento può stare in una directory qualsiasi:

```sh
ln -s "$PWD/luna" ~/.local/bin/cc
cc --version
```

```text
Alpine clang version 22.1.3
```

## Completamento della shell

`luna completion bash`, `luna completion zsh` e `luna completion fish` stampano uno script di completamento per ogni shell. Scrivilo nel posto dove la tua shell cerca i completamenti, e la shell completerà i comandi e i flag di luna.

## Lingue

L'aiuto e i messaggi di luna seguono la variabile `LUNA_LANG`. Il valore `es` dà lo spagnolo, e sono disponibili anche `fr`, `it`, `pt`, `ro` e `ca`. La riga della versione non viene tradotta:

```sh
LUNA_LANG=es luna help run
```

```text
Ejecuta un script Lua, o la entrada del proyecto
```

## Le spiegazioni accettano anche i nomi

`luna --explain` accetta un codice di errore, come `E0201`, e accetta il nome del codice, come `call-nil`. Entrambi danno la stessa spiegazione.

## Gli argomenti di uno script

In uno script, `arg[0]` è il nome che hai digitato, e `arg[1]` e il resto sono gli argomenti. Gli stessi valori arrivano tramite `...` nel blocco principale. Uno script eseguito come `luna run digest.lua access.log` vede `digest.lua` come `arg[0]` e `access.log` come `arg[1]`.

## Gli esempi nei commenti sono test

`luna test` esegue anche gli esempi nei commenti di documentazione dei tuoi moduli. Un commento che mostra `greet.hello("Luna") --> "Hello, Luna!"` viene verificato a ogni esecuzione. [Il tuo primo progetto](../start/project.md) ne mostra uno come test superato.

## Nomi di Lua 5.1 che esistono ancora

`unpack` è una funzione globale in luna, come in Lua 5.1, e `table.unpack` no. Le funzioni deprecate `table.getn` e `math.mod` esistono ancora. Nel tuo codice scrivi `#` al posto di `table.getn`, e `math.fmod` al posto di `math.mod`.

## L'eseguibile è grande di proposito

Il file `luna` è di circa 257 MiB, perché dentro c'è il compilatore. [Un solo binario](../concepts/binary.md) spiega questa scelta.

Vedi anche: [Trappole di Lua 5.1](../tour/gotchas.md) per le differenze più importanti.
