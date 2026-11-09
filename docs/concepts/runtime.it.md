---
title: Esecuzione e compilazione
order: 20
---

# Esecuzione e compilazione

`luna run` e un binario prodotto da `luna build` eseguono il tuo programma sullo stesso runtime Lua 5.1. Il runtime è un solo file C, `src/runtime/runtime.c`, che usano entrambi i percorsi. Riempie `arg`, stampa un traceback quando il programma fallisce e imposta il codice di uscita, come fa il programma standard `lua`. Poiché entrambi i percorsi lo condividono, un programma si comporta allo stesso modo in ciascuno.

Ciò che cambia è da dove arrivano i moduli e com'è fatto l'errore.

- **`luna run`** trova i moduli su disco, nella cartella dello script e nella sua cartella `lib/`. Mostra anche i codici di errore di luna e la riga del sorgente, come mostra [Il tuo primo programma](../start/hello.md).
- **Un binario** ha i moduli al suo interno. Non legge mai un modulo dal disco. Stampa il messaggio di Lua e il traceback, senza il riquadro del codice di luna. Un programma che fallisce in entrambi i modi mostra:

  ```text
  luna run:  error[E0204]: attempt to call field 'raed' (a nil value)
  binary:    typo: typo.lua:2: attempt to call field 'raed' (a nil value)
  ```

## Che cosa fa luna build

`luna build` crea il binario con questi passi:

1. Compila lo script in bytecode Lua, dentro luna.
2. Trova le chiamate `require` nel bytecode, non nel testo. Un commento o una stringa non possono aggiungere un modulo. Segue ogni modulo allo stesso modo, quindi dentro finisce ogni modulo di cui il programma ha bisogno.
3. Compila la VM Lua e il runtime per il target, una volta sola. Conserva il risultato in una cache. La cache è `LUNA_CACHE_DIR`, oppure `$XDG_CACHE_HOME/luna`, oppure `~/.cache/luna`.
4. Scrive un file C che contiene il bytecode e una tabella dei moduli. Il file C non ha codice proprio.
5. Collega il runtime dalla cache, il file C e i moduli `@std` nativi che il programma usa.

Il binario parte senza analizzare il sorgente. Il suo bytecode è già pronto per essere eseguito.

## Perché il binario è piccolo

Un binario contiene la VM, il runtime, il bytecode e solo i moduli `@std` che il programma richiede. La libreria C è collegata in modo statico, quindi il binario non ha bisogno di un interprete né di una libreria condivisa. Lo stesso progetto dà queste dimensioni:

| Modalità | Dimensione in byte | Usala quando |
|---|---|---|
| `-O speed` (predefinita) | 272,152 | vuoi il codice più veloce |
| `-O size` | 235,192 | distribuisci su una connessione lenta |
| `-O debug` | 1,174,992 | fai il debug del binario stesso |

Le dimensioni vengono da un progetto con una `print` e un modulo. Un programma che usa più moduli `@std` è più grande. Il report di compilazione elenca i moduli inclusi.

## Il compromesso

Luna potrebbe copiare il sorgente nel binario e analizzarlo all'avvio, come fanno molti strumenti. Invece lo compila, così l'avvio fa meno lavoro e il binario non dipende dalla presenza di un file sorgente. Il costo è che la compilazione richiede luna. Per eseguire il programma basta il binario da solo.

Vedi anche: [Progetti e radici](roots.md) per come vengono trovati i moduli, e [Target](targets.md) per le piattaforme.
