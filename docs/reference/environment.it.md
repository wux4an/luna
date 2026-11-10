---
title: Variabili d'ambiente
order: 30
---

# Variabili d'ambiente

Luna legge le variabili qui sotto. Nessuna è obbligatoria. Ogni riga indica i comandi che la leggono.

## Cache

| Variabile | Usata da | Significato |
|---|---|---|
| `LUNA_CACHE_DIR` | `luna build` e i comandi che eseguono LuaLS | La directory della cache. Ha la precedenza. |
| `XDG_CACHE_HOME` | lo stesso | La base della cache: la cache è `$XDG_CACHE_HOME/luna`. Si usa quando `LUNA_CACHE_DIR` non è impostata. |
| `HOME` | lo stesso | La base della cache: la cache è `$HOME/.cache/luna`. Si usa quando non sono impostate nessuna delle due precedenti. |
| `LUNA_OFFLINE` | `luna add`, `tidy`, `run`, `test` e `build` | Non vuota né `0`: non usa mai la rete. Un file fissato che non è nella cache è l'errore `E1207`. |

La cache conserva il runtime Lua compilato e i moduli @std compilati che `luna build` riutilizza. Conserva anche i file di cui LuaLS ha bisogno per `luna lint`, `luna fmt`, `luna doc` e `luna lsp`. Quando nessuna delle tre variabili è impostata, questi comandi si fermano con un messaggio che nomina `LUNA_CACHE_DIR` e `HOME`.

## Lingua

| Variabile | Usata da | Significato |
|---|---|---|
| `LUNA_LANG` | ogni comando | La lingua dei messaggi e dell'aiuto: `en`, `es`, `pt`, `fr`, `it`, `ro` o `ca`. |
| `LC_ALL`, `LC_MESSAGES`, `LANG` | ogni comando | La lingua quando `LUNA_LANG` non è impostata. Decide la prima che è impostata e non vuota. |

Per esempio, `LUNA_LANG=es luna --help` stampa l'aiuto in spagnolo. Il codice non viene tradotto: i nomi di comandi, flag e codici di errore sono gli stessi in ogni lingua.

## Controlli

| Variabile | Usata da | Significato |
|---|---|---|
| `LUNA_LINT` | `luna build`, `luna run`, `luna test` | `off`, `0`, `false` o `no` disattiva i controlli del linter in questi comandi: il rifiuto di una compilazione e l'aiuto dopo un errore. `luna lint` continua a funzionare. |

## Log

| Variabile | Usata da | Significato |
|---|---|---|
| `LUNA_LOG` | [`@std.log`] | Il livello più basso e i livelli dei moduli con nome: `LUNA_LOG=debug,db=warn`. I livelli sono `trace`, `debug`, `info`, `warn`, `error` e `off`. |
| `LUNA_LOG_FORMAT` | [`@std.log`] | `text` (il default) o `json`. |

Queste variabili hanno la precedenza sulle opzioni che il programma passa a [`@std.log`]. Un programma può impostarle solo per sé, così chi lo esegue vede sempre di più.

## Colori del terminale

| Variabile | Significato |
|---|---|
| `NO_COLOR` | Non vuota: nessun colore. Vedi [no-color.org](https://no-color.org). |
| `FORCE_COLOR` | Non vuota: colori anche quando l'output non è un terminale. `0` fino a `3` scelgono la profondità: nessuno, 16, 256 o 16 milioni di colori. |
| `COLORTERM` | `truecolor` o `24bit`: 16 milioni di colori. |
| `TERM` | `*-256color` dà 256 colori. `dumb` non ne dà nessuno. |
| `COLORFGBG` | Il colore di sfondo, quando il terminale non lo comunica. |
| `COLUMNS` | La larghezza dell'aiuto, quando l'output non è un terminale. |

## Compilare luna

| Variabile | Usata da | Significato |
|---|---|---|
| `LUNA_JOBS` | `xmake` | Il numero di job paralleli nel container Docker che compila luna. Il default è `2`. |

## Impostate da luna

Luna imposta `LUNA_TRACE` per la sua modalità `--watch` e la rimuove prima di eseguire un programma. Non impostarla tu.

## Non lette da luna

Luna non esegue mai un programma che trova in `PATH`. `luna build`, `luna lint` e `luna fmt` usano gli strumenti che arrivano con luna. Un programma può trovare ed eseguire programmi in `PATH` con [`@std.process`].

## Vedi anche

- [Il comando luna](cli.md): i flag di ogni comando.
- [Luna.toml](toml.md): le impostazioni che un progetto conserva nel proprio file.
