---
title: Riavviare a ogni salvataggio
order: 10
---

# Riavviare a ogni salvataggio

`luna run --watch` riavvia uno script quando cambia un file che lo script ha caricato. `luna test --watch` esegue di nuovo, allo stesso modo, i file di test interessati. Usali mentre modifichi il codice, così l'output corrisponde sempre ai file su disco.

## Riavviare uno script

Avvia lo script con `--watch`:

```sh
luna run --watch app.lua
```

Luna esegue lo script, poi attende. Quando salvi un file che lo script ha caricato, luna esegue di nuovo lo script. Premi `Ctrl-C` per fermare il watcher. Ecco come appare una sessione dopo un salvataggio che cambia `app.lua`:

```text
tick
── exited with code 0 · watching 1 file ──
── restarting: app.lua changed ──
tock
── exited with code 0 · watching 1 file ──
```

Se lo script fallisce, luna stampa l'errore e continua a osservare. Salva la correzione, e luna esegue di nuovo lo script.

## Eseguire l'ingresso del progetto

In un progetto, ometti il file. Luna esegue l'ingresso di `[build] entry`, che per impostazione predefinita è `src/main.lua`:

```sh
luna run --watch
```

Luna riavvia lo script anche quando cambia `Luna.toml`.

## Pulire lo schermo prima di ogni esecuzione

Aggiungi `--clear` così che ogni esecuzione parta da uno schermo vuoto:

```sh
luna run --watch --clear
```

## Eseguire i test a ogni salvataggio

`luna test --watch` esegue i file di test una volta. Dopo, esegue di nuovo solo i file di test che caricano un file modificato, e i file di test aggiunti:

```sh
luna test --watch
```

Aggiungi `--clear` allo stesso modo: `luna test --watch --clear`.

## Cosa può andare storto

- Una modifica a un file che lo script non carica non riavvia lo script. Luna osserva i moduli Lua caricati con `require`, e i file che [`@std.embed`] legge. Un file che lo script apre con [`@std.fs`] non viene osservato.
- Un file di test che non carica un file modificato non viene eseguito di nuovo.

## Vedi anche

- [Organizzare e filtrare i test](tests.md): le opzioni di `luna test`.
- [Leggere, scrivere e osservare file](files.md): osservare una directory dal tuo codice.
