---
title: Documenta il codice
order: 60
---

# Documenta il codice

`luna doc` costruisce un sito di documentazione a partire dai commenti del tuo codice Lua. Un commento sopra una funzione documenta quella funzione, e ogni esempio in un commento viene eseguito come test. Questa guida mostra come scrivere i commenti, controllare gli esempi e pubblicare il sito.

## Scrivi un commento di documentazione

Un commento di documentazione inizia con `---` e si trova subito sopra la funzione o la tabella che descrive. La sua prima frase è il riassunto che appare nelle liste. Le righe `---@param` e `---@return` indicano i tipi dei valori. Un esempio è un blocco `lua` dentro il commento:

```lua no-run
local greet = {}

--- A greeting for `name`.
---
--- ```lua
--- greet.hello("Luna")  --> "Hello, Luna!"
--- ```
---@param name string
---@return string
function greet.hello(name)
  return ("Hello, %s!"):format(name)
end

return greet
```

L'esempio nel commento è un test. Mostra il valore che la funzione restituisce, e `luna test` lo controlla.

## Leggi un nome nel terminale

Dai a `luna doc` un nome per stampare la sua documentazione nel terminale. Per `greet.hello`, stampa la firma della funzione, il suo riassunto, e i suoi parametri e valori di ritorno:

```sh
luna doc greet.hello
```

Un nome viene cercato nei moduli del progetto, e poi in `@std`. I nomi di `@std` si scrivono con il prefisso, come nel codice: `luna doc @std.fs.read`. Un nome richiede un progetto, cioè un `Luna.toml` nella directory o sopra di essa. Fuori da un progetto, `luna doc greet.hello` si ferma subito con l'errore `E0715`. I nomi di `@std` funzionano ovunque.

## Documenta i file

Dai a `luna doc` il percorso di uno o più file Lua per documentare quei file, in un progetto o no:

```sh
luna doc ./hello.lua
luna doc a.lua b.lua
```

Il terminale mostra ogni modulo dei file con ogni elemento per intero. Un argomento è un file quando è un file esistente, o quando termina con `.lua`. Un file `.lua` che non esiste è l'errore `E0716`. File e nome insieme sono l'errore `E0717`.

Anche le altre opzioni funzionano sui file. `-o dir` e `--serve` creano un sito con solo quei file. `--check` esegue i loro esempi e controlla la loro documentazione. `--coverage` e `--format` usano solo quei file.

```sh
luna doc ./hello.lua -o site
luna doc ./hello.lua --check
```

## Leggi la documentazione di luna e di @std

`luna doc @std` elenca i moduli della libreria standard nel terminale, ognuno con il suo riassunto, e `luna doc @std.fs.read` mostra un solo nome. Entrambi funzionano ovunque. `@std` non scrive mai un sito: `-o` e `--serve` con esso si fermano con l'errore `E0718`. `--format md|json`, `--check` e `--coverage` funzionano con `@std`; `--format` scrive sull'uscita standard.

Per leggere tutta la documentazione di luna, le sue guide e il riferimento di `@std`, come sito, esegui:

```sh
luna --tour
```

Serve il sito che la compilazione di luna ha installato accanto al binario, su `localhost`, dalla porta 4242 (o la successiva libera), finché non premi Ctrl-C.

Il sito di un progetto collega i nomi di `@std` solo quando `[doc] std_url` indica dove si trova il loro riferimento; senza di esso sono semplice codice.

## Controlla gli esempi

`luna doc --check` esegue gli esempi della documentazione, come fa `luna test`. Non scrive nulla. Un esempio che fallisce è un errore, con il codice `L8002`:

```sh
luna doc --check
```

```text
src/greet.lua (0.08 s)
  ✓ doc: greet.hello (block 1)

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Trova i nomi senza documentazione

`luna doc --coverage` mostra la percentuale di ogni modulo che ha documentazione ed esempi:

```sh
luna doc --coverage
```

```text
module  documented  with examples
greet   1/2  50%    1/1 100%
messy   0/1   0%    —
typo    0/1   0%    —
total   1/4  25%    1/1 100%
```

Anche i lint `doc` controllano i commenti. Per esempio, `broken-doc-link` segnala un collegamento a un nome che non esiste. Vedi [Codici di errore e lint](../reference/codes.md).

## Costruisci il sito

Esegui `luna doc` senza un nome. Scrive il sito in `dist/doc`, che è l'`output` di `[doc]`:

```sh
luna doc
```

```text
luna doc: 32 page(s) in dist/doc
```

Apri `dist/doc/index.html` in un browser. Il sito è una cartella di file statici. Copia la cartella su un web server qualsiasi per pubblicarla.

Per vedere le modifiche mentre scrivi, esegui `luna doc --serve`. Serve il sito su `localhost`, lo ricostruisce a ogni modifica e ricarica il browser.

## Aggiungi guide

Ogni file Markdown in `docs` è una pagina del sito. Una guida inizia con un front matter che indica il suo titolo e il suo posto nella barra laterale:

```md
---
title: Your first project
order: 30
---
```

La directory `docs` è quella predefinita. Imposta `guides` in `[doc]` per usare un'altra directory. Per collegare un elemento del codice, scrivi il suo nome tra parentesi quadre e in formato codice, come in ``[`greet.hello`]``.

## Traduci le guide

Scrivi una traduzione come file Markdown accanto all'originale. Aggiungi la lingua al nome, prima di `.md`: `docs/start/hello.md` in spagnolo è `docs/start/hello.es.md`, e la home `docs/index.md` è `docs/index.es.md`. Non c'è nessuna configurazione da fare.

```text
docs/
  index.md
  index.es.md
  start/
    hello.md
    hello.es.md
```

Le lingue sono i valori che `language` accetta in `[doc]`: `en`, `es`, `pt`, `fr`, `it`, `ro` e `ca`. Un nome come `v1.2.md` è una guida normale, perché `2` non è una lingua.

`luna doc` costruisce il sito una volta per ogni lingua che trova. La lingua delle guide (`language`, `en` per impostazione predefinita) è alla radice del sito. Ogni altra lingua sta in una directory propria: `es/index.html`, `es/guide.start.hello.html`, `es/std.fs.html`. In ogni lingua:

- Il testo del sito (Search, Parameters, Returns) è in quella lingua.
- Una guida è la sua traduzione, quando esiste. Altrimenti è l'originale, con una nota che dice che non è ancora tradotta.
- Le pagine di moduli e tipi sono le stesse. I commenti di documentazione non vengono tradotti.
- Ogni guida ha il titolo e l'`order` del suo front matter.
- Un collegamento a un'altra guida, come `[next](next.md)`, va alla pagina della stessa lingua.
- La ricerca, l'indice e le copie Markdown sono quelli di quella lingua.

Quando il sito ha più lingue, la barra in alto ha un menu per cambiare lingua. Ogni voce è un collegamento alla stessa pagina.

Una traduzione è una guida, e il suo codice può differire da quello dell'originale. `luna test` e `luna doc --check` eseguono i suoi esempi come test propri, e controllano i suoi blocchi `no-run`.

Una traduzione richiede il suo originale. Se `docs/start/hello.md` non esiste, `docs/start/hello.es.md` è un errore, `E0714`, che indica il file. Anche una traduzione nella lingua delle guide è un errore.

## Imposta le impostazioni del sito

La tabella `[doc]` di `Luna.toml` imposta il titolo, il logo, il colore di accento e i collegamenti ai file sorgente. Vedi [Luna.toml](../reference/toml.md).

## Cambia i colori

Imposta i colori del sito in `[doc.theme]`, e i colori del suo tema scuro in `[doc.theme.dark]`. Ogni nome è facoltativo:

```toml
[doc.theme]
accent = "#c2185b"
background = "#fdf6e3"

[doc.theme.dark]
accent = "#ff79c6"
background = "#282a36"
keyword = "#bd93f9"
```

Costruisci di nuovo il sito per vederli. Ogni nome che il tema accetta è in [`[doc.theme]`](../reference/toml.md#doctheme).

## Cosa può andare storto

- Un esempio che fallisce ferma `luna doc --check` con codice di uscita `1`. Leggi il messaggio: indica la riga del commento.
- Una traduzione senza il suo originale ferma `luna doc`, `luna doc --check` e `luna test` con `E0714`. Scrivi l'originale, oppure rinomina il file.
- Un nome privato, come `_helper` o uno marcato con `---@private`, viene lasciato fuori dal sito. Usa `--private` per includerlo.

## Vedi anche

- [Organizza e filtra i test](tests.md): i test che `luna test` esegue, con gli esempi.
- [Configura un progetto](config.md): le impostazioni `[doc]` in `Luna.toml`.
