---
title: Guide pratiche
order: 40
---

# Guide pratiche

Ogni guida risponde a una sola domanda. Trova l'obiettivo che hai e leggi la sua guida. Gli esempi che girano sono testati, quindi mostrano ciò che luna fa oggi.

## Strumenti

- [Riavviare a ogni salvataggio](watch.md): esegui di nuovo uno script o i test quando cambia un file.
- [Organizzare e filtrare i test](tests.md): dai un nome ai file, raggruppa i test ed eseguine alcuni.
- [Misurare il codice](bench.md): misura quanto tempo impiega una funzione.
- [Vedere come si incastrano i moduli](graph.md): un albero, un'immagine o una mappa delle dimensioni dei moduli del programma, con `luna graph`.
- [Configurare il linter](lint.md): trova i problemi, cambia i loro livelli e correggili.
- [Formattare il codice](format.md): mantieni il layout del codice uguale in ogni file.
- [Documentare il codice](document.md): scrivi i commenti di documentazione e costruisci il sito.
- [Configurare un progetto](config.md): imposta il punto di ingresso, l'output, i target e i test in `Luna.toml`.
- [Eseguire i task di un progetto](project-tasks.md): dai un nome ai lavori in `Luna.toml` ed eseguili con `luna task`.
- [Usare le librerie di altri](dependencies.md): aggiungi librerie git con `luna add` e tienili fedeli con `luna tidy`.
- [Usare luna dentro LÖVE, Cuberite e altri motori](bridge.md): raggiungi `@std` dal Lua di un motore, con `luna bridge`.

## Compilazione

- [Compilare per un'altra CPU](cross.md): crea un binario per un altro target.
- [Rendere un binario più piccolo](size.md): scegli l'ottimizzazione e mantieni il binario piccolo.
- [Includere file nel binario](embed.md): incorpora i file che il programma legge.
- [Compilare C con luna cc](native.md): compila programmi C con il compilatore incluso in luna.
- [Esegui codice prima della compilazione](build-script.md): genera moduli, compila C e scarica sorgenti con `build.lua`.

## Programmi

- [Leggere, scrivere e osservare file](files.md): lavora con file, directory e percorsi.
- [Leggere i file di configurazione](settings.md): leggi TOML, YAML, JSON, `.env` e variabili d'ambiente.
- [Scrivere un'app a riga di comando](commands.md): leggi flag, argomenti e sottocomandi.
- [Servire HTTP](server.md): route, middleware e risposte.
- [Chiamare un'API HTTP](client.md): invia richieste e leggi le risposte.
- [Usare un database](database.md): SQLite, transazioni e migrazioni.
- [Eseguire più cose insieme](tasks.md): task, gruppi, canali e timeout.
- [Eseguire altri programmi](processes.md): avvia processi e leggi il loro output.
- [Analizzare il testo](parsing.md): pattern, espressioni regolari, parser e CSV.
- [Lavorare con date e fusi orari](dates.md): analizza, formatta e converti gli orari.
- [Fare hash delle password e cifrare i dati](secrets.md): password, hash, chiavi e valori casuali.
- [Tradurre un programma](translate.md): messaggi in più lingue, con i plurali.
- [Generare testo e HTML](templates.md): template con valori, e HTML sicuro da scrivere.
