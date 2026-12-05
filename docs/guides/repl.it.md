---
title: Provare il codice nel REPL
order: 5
---

# Provare il codice nel REPL

Il REPL è dove scrivi Lua e ne vedi subito i risultati. Usalo per provare un'idea, esplorare una funzione di [`@std.fs`] o caricare i moduli del tuo progetto e chiamarli. `luna -e` e `luna -` eseguono codice che non è in un file.

## Avviarlo

Esegui `luna repl`. Eseguire `luna` da solo, in un terminale, è lo stesso.

```sh
luna repl
```

In un terminale con i colori, luna ti accoglie con una targa, e la luna del giorno è nella sua cornice. Un terminale stretto, o senza colori, riceve una sola riga. `luna repl -q` parte senza benvenuto e finisce senza saluto.

```text
> 1 + 1
2
> local fs = require("@std.fs")
> fs.read
function: @std.fs.read(path)   Legge un file intero e ne restituisce il contenuto come byte.
```

## Scrivere codice

- **Un'espressione mostra il suo valore.** `x = 1` non stampa nulla e `x` stampa `1`. Più valori sono separati da tabulazioni, come fa `print`.
- **Un'istruzione non finita continua sulla riga successiva.** Il prompt `…` è rientrato secondo i blocchi aperti. Premi `Alt-Invio` per aggiungere una riga a un input già completo. Una riga vuota dopo un input aperto lo esegue, e l'errore si vede.
- **Un `local` di livello superiore resta vivo.** `local fs = require("@std.fs")` su una riga, `fs.read` sulla successiva. Differisce da Lua in un punto: un nome dichiarato di nuovo (`local x = 1`, poi `local x = 2`) è una sola variabile, quindi una funzione che ha usato il primo `x` vede il secondo.
- **`_` tiene l'ultimo risultato.** `_1`, `_2` e gli altri tengono ciascuno dei suoi valori.
- **Un elenco di record è una tabella** quando sta nel terminale.
- **Un errore è mostrato come luna mostra tutti gli errori**, con il suo codice e il traceback del solo tuo codice. La sessione continua.

Ctrl-C cancella l'input; con l'input vuoto esce dal REPL, come Ctrl-D. Mentre il codice gira, lo ferma e stampa `interrupted`; ciò che è girato prima resta. Il codice bloccato dentro una sola funzione C non arriva mai a un punto in cui luna possa fermarlo: premi Ctrl-C due volte in un secondo e il REPL termina.

## Tasti

| Tasto | Fa |
|---|---|
| Frecce, `Ctrl-A` / `Ctrl-E`, `Alt-B` / `Alt-F` | spostare per carattere, a inizio e fine riga, per parola |
| `Ctrl-W`, `Ctrl-U`, `Ctrl-K`, `Ctrl-Y` | tagliare una parola, fino all'inizio, fino alla fine, e incollare |
| `Su`, `Giù` | scorrere la cronologia per ciò che hai scritto |
| `Ctrl-R` | cercare nella cronologia |
| `Tab` | completare un nome |
| `Ctrl-L` | pulire lo schermo |
| `Ctrl-C` | cancella l'input; con l'input vuoto, esce |
| `Ctrl-D` | uscire, con l'input vuoto |

La cronologia è in `$XDG_STATE_HOME/luna/history` (`~/.local/state/luna/history`), leggibile solo da te. Un input che inizia con uno spazio non è conservato.

## Completare i nomi

`Tab` completa ciò che c'è davvero: i nomi della tua sessione, i campi di un valore (`string.fo` diventa `string.format`) e, dentro `require("…")`, i moduli di [`@std`] e del tuo progetto. luna legge i nomi senza chiamare nessuna tua funzione.

Un candidato è inserito. Con più candidati, luna inserisce ciò che hanno in comune e mostra un menu sotto la riga. `Tab` e le frecce vi si muovono, `Invio` prende il nome e `Esc` lo chiude. Il menu dice cos'è il nome selezionato e, quando luna lo sa, il suo riepilogo.

Dentro una chiamata a una funzione documentata, un suggerimento attenuato dopo la riga mostra la sua firma: `fs.read(` mostra `@std.fs.read(path)`. La documentazione si costruisce in background la prima volta che serve, quindi il prompt non aspetta mai.

## Comandi

Una riga che inizia con `:` è un comando del REPL.

| Comando | Fa |
|---|---|
| `:help` | i tasti e i comandi |
| `:doc <nome>` | la documentazione di un nome, come la mostra `luna doc`: `:doc @std.fs.read`, `:doc greet.hello`, `:doc fs.read` |
| `:load <file>` | esegue un file nella sessione: i suoi globali diventano della sessione, i suoi locali restano suoi |
| `:reload [modulo]` | dimentica un modulo, o tutti quelli del progetto che sono caricati, così il prossimo `require` lo esegue di nuovo |
| `:reset` | riparte con una sessione nuova |
| `:clear` | pulisce lo schermo |
| `:quit` | esce |

## Task

Un task che [`@std.async`] ha avviato continua a girare mentre scrivi, e ciò che stampa appare sopra il prompt. Un'espressione il cui valore è un task è attesa, e i suoi risultati sono stampati:

```text
> local async = require("@std.async")
> async.spawn(function() async.sleep(1) return 42 end)
42
```

Assegna il task per tenerlo senza attendere: `t = async.spawn(…)`.

## In un progetto

Avviato dentro un progetto (una directory con `Luna.toml`, o sotto una), il REPL trova i moduli come fa `luna run`: la directory dell'entry, la sua `lib/`, le librerie di `Luna.lock` e i moduli che genera `build.lua`. L'entry in sé non viene eseguita.

```sh
cd my-project
luna repl
```

```text
> local greet = require("greet")
> greet.hello("Luna")
"Hello, Luna!"
```

Dopo aver cambiato un file, `:reload` lo esegue di nuovo al prossimo `require`. Un progetto che costruisce moduli in C con `build.lua` riceve un avviso: luna non carica oggetti condivisi, quindi quei moduli non si possono richiedere nel REPL. Esegui il codice in un programma che li linki, con `luna run` o `luna test`.

## Su una pipe

Quando il suo input non è un terminale, `luna repl` legge un input alla volta e scrive i risultati senza colori, senza editing e senza prompt. È così che lo usano script e agenti:

```sh
printf 'local fs = require("@std.fs")\nfs.is_dir(".")\n' | luna repl
```

```text
true
```

Termina con stato 0, o 1 se l'ultimo input è fallito.

Una prima riga che inizia con `#!` viene saltata. Un'espressione il cui valore è un task viene attesa, e un task che non finisce mai lascia la sessione in attesa: assegnalo (`t = async.spawn(…)`) per lasciarlo correre, oppure dai a ogni input un limite di tempo con `luna repl --timeout 5`. Ciò che un input stampa viene scritto prima di leggere il successivo.

## Eseguire codice senza file

`luna -e` esegue il codice che lo segue, come il `-c` di Python. Gli argomenti successivi sono in `arg` e `...`:

```sh
luna -e 'print(1 + 1)'
luna -e 'print(...)' one two
```

`luna -` esegue il programma che legge dallo standard input:

```sh
echo 'print("from a pipe")' | luna -
```

`luna run -` fa lo stesso e accetta i flag di `luna run`.

Entrambi girano come `luna run` esegue un file: gli stessi moduli, gli stessi codici di uscita, e i task di [`@std.async`] sono attesi alla fine. Non eseguono `build.lua`.

## Eseguire codice in una scatola

Il REPL esegue il tuo codice in una scatola di [`@std.sandbox`], e i tuoi programmi possono fare lo stesso. Una scatola è uno stato Lua a sé, con i suoi globali, i suoi moduli e la sua memoria, e si può limitare in tempo e in istruzioni:

```lua
local sandbox = require("@std.sandbox")
local box = assert(sandbox.new({ std = { "json" } }))
local run = assert(box:load("return 1 + 1"))
run() --> 2
box:close()
```

Un limite viene controllato tra le istruzioni. Una singola chiamata lunga a una funzione C, come un pattern Lua che torna indietro senza fine, viene raggiunta solo quando ritorna.
