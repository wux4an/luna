---
title: Rendere un binario più piccolo
order: 90
---

# Rendere un binario più piccolo

Un binario contiene il runtime Lua, i moduli che il programma carica e i moduli di `@std` che richiede. Questa guida mostra come rendere il binario più piccolo, e cosa lo rende più grande.

## Ottimizzare per la dimensione

Passa `-O size` a `luna build`. Ottimizza il codice C per la dimensione e rimuove il codice che il binario non usa:

```sh
luna build app.lua -O size
```

Il valore predefinito, `-O speed`, crea un binario che gira più velocemente ed è un po' più grande. `-O debug` mantiene tutto, ed è il più grande. Vedi [Target e modalità di ottimizzazione](../reference/targets.md).

## Confrontare le dimensioni

Queste dimensioni vengono da questa versione di luna, compilata per `linux/amd64`. Un programma che stampa una riga, e programmi che richiedono un modulo di `@std`:

| Programma | `-O speed` | `-O size` |
|---|---|---|
| `print("hello")` | 271.672 byte | 234.712 byte |
| richiede `@std.json` | 308.312 byte | 266.296 byte |
| richiede `@std.markdown` | 783.672 byte | 694.808 byte |
| richiede `@std.regex` | 973.240 byte | 796.856 byte |

Le dimensioni cambiano tra le versioni di luna. Misura il tuo programma con `ls -l` dopo ogni compilazione.

## Richiedere solo ciò che usi

Luna collega un modulo della libreria standard solo quando il programma lo richiede con un nome letterale, come `require("@std.regex")`. Un modulo che il programma non richiede mai non aggiunge nulla al binario. Un modulo con una grande libreria, come [`@std.regex`] o [`@std.markdown`], aggiunge di più. Se ti serve una sola funzione, valuta un modulo con meno codice.

## Togliere le informazioni di debug

`-O speed` e `-O size` rimuovono i simboli e le funzioni non usate. I numeri di riga del codice Lua restano, quindi un traceback indica ancora le righe. Usa `-O debug` solo quando ti servono le informazioni di debug del codice C.

## Cosa può andare storto

- `-O size` crea un binario che non è più veloce. Usa `-O speed` quando il programma fa lavoro pesante, e misura entrambi.
- Un modulo che il programma richiede tramite una variabile non viene trovato da `luna build`, quindi non viene collegato. Usa un nome letterale in `require`.

## Vedi anche

- [Target e modalità di ottimizzazione](../reference/targets.md): cosa cambia in ogni modalità.
- [Includere file nel binario](embed.md): i file che entrano in un binario.
