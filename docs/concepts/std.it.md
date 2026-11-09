---
title: La libreria standard
order: 40
---

# La libreria standard

`@std` è la libreria standard di luna. Ha moduli per file, processi, testo e formati di dati, tempo, rete, HTTP, database, concorrenza, crittografia e programmi a riga di comando. Carichi un modulo con `require("@std.json")`. L'alias `std.json` carica la stessa tabella, quindi funzionano entrambi i nomi.

Tre decisioni danno forma alla libreria, e il resto di questa pagina le spiega.

## Una sola convenzione per gli errori

Una funzione che può fallire per un motivo normale restituisce tre valori: `nil`, un messaggio per le persone e un codice per i programmi. Il codice è una breve stringa il cui significato non cambia mai. Il tuo programma decide in base al codice, e ti mostra il messaggio, oppure lo mostra alla persona che esegue il programma:

```lua
local json = require("@std.json")

local value, message, code = json.decode("{")
value --> nil
code --> "invalid"
message --> "json.decode: line 1, column 2: unexpected end of text"
```

I codici che restituiscono i moduli provengono da un'unica lista. I più comuni sono questi:

| Codice | Significato |
|---|---|
| `not_found` | Un file, una directory, un programma o un processo non esiste. |
| `exists` | Ciò che hai chiesto di creare è già presente. |
| `permission` | Il sistema non consente l'operazione. |
| `invalid` | L'input è malformato, per esempio un testo JSON o una data. |
| `timeout` | È stato raggiunto un limite di tempo. |
| `limit` | Input o output ha superato un limite che la funzione impone. |
| `closed` | L'input è finito prima che la funzione avesse ciò che le serviva. |
| `io` | Qualsiasi altro errore del sistema. |

Un argomento sbagliato è un bug del tuo programma, non una condizione da gestire. Una funzione con un argomento sbagliato, come un numero dove dovrebbe esserci un percorso, solleva un errore nella chiamata. L'errore indica la riga di chi ha chiamato.

Gli iteratori seguono la stessa regola. Un iteratore che non può restituire `nil` senza terminare il ciclo restituisce l'errore come elemento. Ogni modulo dice come i propri iteratori segnalano gli errori.

## Ogni modulo documenta le sue funzioni con esempi

Ogni funzione di `@std` ha una voce di riferimento con un esempio, e ogni esempio gira come test. I test controllano la documentazione oltre al codice: quando un esempio smette di essere vero, il suo test fallisce. Leggi una voce nel terminale con `luna doc @std.json.decode`.

## In un binario entra solo ciò che usi

Un binario contiene i moduli standard che il suo programma richiede, e nessun altro. Luna li elenca nel suo report di compilazione, come mostra [Un comando todo](../projects/todo.md). Un modulo porta con sé i moduli da cui dipende, quindi il report può elencarne più di quanti il programma ne nomini.

Alcuni moduli sono misti: un'API Lua sopra un nucleo nativo scritto in C. Vedi solo l'API Lua. Il nucleo C viene collegato quando un modulo ne ha bisogno, e viene compilato per ogni target.

## Perché una sola convenzione

Ogni modulo fallisce allo stesso modo, quindi impari la convenzione una volta sola. L'alternativa è che ogni modulo inventi i propri errori, con eccezioni in alcuni punti e `nil` in altri. Allora devi leggere il sorgente di ogni modulo per sapere che cosa può succedere. Con una sola convenzione, `assert` trasforma ogni fallimento in un errore quando non vuoi gestirlo, come mostra [Errori](../tour/errors.md).

Vedi anche: [Codici di errore](errors.md) per i codici che luna stampa, e la [libreria standard](../std/index.md) per ogni modulo.
