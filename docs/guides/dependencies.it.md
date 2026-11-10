---
title: Usare le librerie di altri
order: 85
---

# Usare le librerie di altri

Un progetto può usare una libreria Lua di un repository git. `luna add` la nomina una volta, `Luna.lock` la fissa a byte esatti, e `luna run`, `luna test`, `luna build`, `luna lint` e `luna lsp` trovano i suoi moduli come se fossero tuoi. Luna non ha bisogno del programma git: scarica via HTTPS e compila il C con il proprio compilatore. Questa guida mostra come aggiungere, aggiornare e togliere una dipendenza.

## Aggiungere una dipendenza

Nomina un repository git come in Go, senza schema:

```sh
luna add github.com/rxi/json.lua
luna add github.com/kikito/inspect.lua
```

```text
+ github.com/rxi/json.lua v0.1.2 (json)
+ github.com/kikito/inspect.lua v3.1.3 (inspect)
```

Luna scrive il requisito nella tabella `[dependencies]` di `Luna.toml`, fissa i file esatti in `Luna.lock` (fai il commit di entrambi) e tiene una copia dei moduli in `.luna/deps/`, che legge l'editor. Poi `require("json")` funziona.

```toml
[dependencies]
"github.com/rxi/json.lua" = "v0.1.2"
"github.com/kikito/inspect.lua" = "v3.1.3"
```

Un requisito git `v0.1.2` accetta tag più nuovi compatibili (`>= 0.1.2, < 0.2.0`). `{ commit = "4f1c0de2" }` fissa un commit.

## Cambiare una versione

`luna add nome@versione` imposta un requisito, `@commit` fissa un commit e `@latest` aggiorna. Nient'altro si muove se non lo chiedi: una versione di `Luna.lock` che soddisfa ancora tutti i requisiti viene mantenuta.

```sh
luna add github.com/kikito/inspect.lua@v3.0.0
luna add github.com/rxi/json.lua@latest
```

## Tenere i file fedeli al codice

`luna tidy` legge i moduli che il tuo codice richiede. Aggiunge le dipendenze di `Luna.toml` che mancano in `Luna.lock`, toglie quelle che nulla richiede, scarica i file mancanti e controlla ogni albero fissato con il suo hash. `luna tidy --check` non cambia nulla ed esce con 1 se qualcosa cambierebbe, utile in CI.

```sh
luna tidy
luna tidy --check
```

Un modulo che nessuna dipendenza dà è l'errore `E1202`, e luna non indovina mai da dove viene: indica la sorgente con `luna add`.

## C in una dipendenza

Una dipendenza può portare codice C con il suo `build.lua`. Luna esegue quello script nella sandbox di build quando il tuo progetto compila, esegue o testa, compila il C con il proprio compilatore per ogni target e collega il modulo solo ai programmi che lo richiedono. Ciò che lo script chiede (scaricare con `build.fetch`, eseguire un programma) richiede il tuo permesso, chiesto a nome della dipendenza; `--allow-run=<programma>` o `-A` su `luna build`, `luna run` e `luna test` lo concede. Vedi [Esegui codice prima della compilazione](build-script.md).

## Offline e sicuro

`--offline`, o `LUNA_OFFLINE=1`, non tocca mai la rete: un file che non è nella cache di luna è l'errore `E1207`. I download usano solo HTTPS, e un host che serve byte diversi da quelli fissati nel lock è l'errore `E1203`, mai un aggiornamento.

La cache è privata del suo utente: luna si fida della chiave `deps.key` e degli alberi che contiene, quindi devono essere tuoi (una chiave con permessi di gruppo o altri, un link o una directory in cui tutti possono scrivere è l'errore `E1215`). Una cache ripristinata da un job di cui non ti fidi e condivisa con le tue build è una decisione di fidarsi.

## Vedi anche

- [Configurare un progetto](config.md): le altre impostazioni di `Luna.toml`.
- [Il comando luna](../reference/cli.md): `luna add` e `luna tidy`.
- [Luna.toml](../reference/toml.md): la tabella `[dependencies]`.
