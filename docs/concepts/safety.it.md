---
title: Valori predefiniti sicuri
order: 70
---

# Valori predefiniti sicuri

La libreria standard sceglie il comportamento sicuro quando non dici altrimenti. Ogni predefinito protegge da un errore comune: dati persi, memoria esaurita da input ostili, o un programma che attende per sempre. Puoi cambiare la maggior parte di questi valori con un'opzione, e ogni modulo lo dice nella propria pagina. Un cambiamento nel codice è visibile, quindi chi legge vede la decisione.

## Rifiuta una cancellazione senza condizione

[`@std.sql`] rifiuta di cancellare o aggiornare un'intera tabella per sbaglio. Una cancellazione richiede una condizione, oppure l'esplicito `all_rows()` per l'intera tabella:

```lua
local sql = require("@std.sql")

local items = sql.table("items", { id = sql.id(), name = sql.text() })
local db = assert(sql.open("sqlite::memory:", { schema = { items } }))
assert(db:sync())
db:delete(items) --> error: sql: delete without a condition
```

## Scrivi i file tutti insieme

`write` di [`@std.fs`] con `atomic = true` scrive un file temporaneo e lo rinomina sopra quello vecchio. Chi legge vede il file vecchio o la sostituzione completa. Non vede mai metà della sostituzione, anche se il programma si ferma a metà.

## Limita ciò che la decompressione produce

[`@std.compress`] smette di decomprimere a 64 MiB, a meno che tu non passi `max`. Un piccolo file compresso può espandersi fino a gigabyte. Il limite impedisce a un file del genere di usare tutta la memoria.

## Limita ciò che una richiesta può inviare

[`@std.http.server`] legge al massimo 64 KiB di intestazioni di richiesta, e un corpo di richiesta di al massimo 4 MiB. Imposta `body_limit` in `server.app` per cambiare il limite del corpo.

[`@std.net`] interrompe una riga più lunga di 64 KiB, e restituisce il codice `too_long` invece di continuare a leggere.

## Ferma un'espressione regolare che fa troppo backtracking

Con `match_limit` impostato, [`@std.regex`] interrompe una corrispondenza che richiede troppo lavoro, e restituisce il codice `limit`. Impostalo quando il pattern lavora su un testo che arriva dall'esterno.

## Attendi un database bloccato, poi fallisci

[`@std.sqlite`] attiva le chiavi esterne e il write-ahead logging, e attende fino a 5 secondi un blocco prima di fallire. La sua opzione `untrusted` limita ciò che il SQL può fare. Usala per SQL o per un file di database che arriva da fuori.

## Controlla i certificati per impostazione predefinita

[`@std.tls`] controlla ogni certificato e ogni nome rispetto alle radici fidate del sistema. L'opzione `insecure = true` salta i controlli, e il programma scrive allora un avviso su stderr.

## Esegui i programmi senza una shell

[`@std.process`] esegue un programma da una lista di argomenti. Non passa mai gli argomenti attraverso una shell, quindi un nome di file con uno spazio o un punto e virgola non può eseguire un altro comando. La sua opzione `timeout` ferma il programma e ogni programma che ha avviato.

## Tieni gli archivi dentro la loro cartella

[`@std.archive`] rifiuta di estrarre una voce il cui percorso esce dalla cartella di destinazione, tramite `..` o tramite un link.

## Perché i valori predefiniti proteggono

L'alternativa è un'API che funziona finché l'input è normale, e poi fallisce in un modo che non avevi previsto. I valori predefiniti di luna falliscono presto e dicono il motivo, con un codice che puoi verificare. Un valore predefinito si allenta scrivendo un'opzione, e l'opzione resta nel codice per il lettore successivo.

Vedi anche: [Codici di errore](errors.md) per i codici che questi limiti restituiscono, e [La libreria standard](std.md) per la convenzione che seguono.
