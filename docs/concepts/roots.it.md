---
title: Progetti e radici
order: 30
---

# Progetti e radici

Un progetto è una directory con un file `Luna.toml`. La sua radice è la directory più vicina che contiene quel file, risalendo dalla directory del punto di ingresso. Se nessun file del genere esiste sopra il punto di ingresso, la radice è la directory del punto di ingresso stesso.

La radice decide tre cose: dove luna cerca i tuoi moduli, quali impostazioni si applicano e come compaiono i nomi dei file nei messaggi.

## Trovare la radice

Luna trova la radice a partire dal punto di ingresso, non dalla tua directory di lavoro. Quindi `luna run` dà lo stesso risultato dalla radice del progetto e da qualsiasi directory al suo interno. In un progetto creato con `luna init`, il punto di ingresso è `src/main.lua`. Ecco un errore in `src/greet.lua`, eseguito dalla radice:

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

Eseguilo da `src` con `cd src && luna run`, e il messaggio indica lo stesso file: `src/greet.lua:4`.

## Trovare i moduli

`luna run` cerca un modulo in due posti: la directory del punto di ingresso e la sua directory `lib/`. Un nome con un punto è un percorso di directory, quindi `require("util.text")` carica `util/text.lua`. I percorsi di ricerca derivano dal punto di ingresso, non dalla tua directory di lavoro.

`luna test` aggiunge la directory del punto di ingresso al percorso di ricerca di ogni file di test. Per questo un test in `tests/` può fare `require("greet")` e caricare `src/greet.lua`.

## Perché i nomi dei file sono relativi alla radice

Un messaggio indica un file come `src/greet.lua`, relativo alla radice, e non con il percorso assoluto. Due cose dipendono da questa scelta:

- Lo stesso testo di errore compare da qualsiasi directory. Il tuo editor, il terminale e un job di integrazione continua vedono lo stesso messaggio.
- `luna build` scrive i nomi dei file dentro il binario. Poiché i nomi sono relativi alla radice, due copie dello stesso progetto in directory diverse danno gli stessi byte. [Un solo binario](binary.md) spiega perché questo conta.

L'alternativa è il percorso completo che fornisce il sistema operativo. È più preciso, ma cambia a seconda della directory in cui vive il progetto.

## Impostazioni

Luna legge le impostazioni dal `Luna.toml` della radice. Ogni sezione di quel file ha la sua voce nel [riferimento](../reference/toml.md).

Vedi anche: [Il tuo primo progetto](../start/project.md) per i file che scrive `luna init`.
