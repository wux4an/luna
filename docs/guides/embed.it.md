---
title: Includi file nel binario
order: 100
---

# Includi file nel binario

[`@std.embed`] inserisce file in un binario. Un programma che `luna build` crea può leggere uno schema, un template o una pagina web da dentro sé stesso, così il binario gira senza altri file accanto. Questa guida incorpora un file e un insieme di file, e li legge.

Gli esempi qui sotto richiedono file accanto allo script. I loro blocchi non vengono eseguiti nei test, quindi sono mostrati così come sono scritti.

## Incorpora un file

[`embed.file`] dichiara un file e restituisce il suo contenuto. Dagli un percorso letterale, una stringa scritta nel codice, così `luna build` trova il file. Con `schema.sql` accanto allo script:

```lua no-run
local embed = require("@std.embed")

local schema = embed.file("schema.sql")
print(#schema > 0)
```

Sotto `luna run`, il file viene letto dal disco quando la chiamata viene eseguita. In un binario, il file è dentro il programma, e il disco non viene letto.

## Incorpora un insieme di file

[`embed.files`] dichiara ogni file che corrisponde ai suoi pattern. Restituisce un file system in sola lettura con le funzioni `read`, `list`, `exists` e `size`. I pattern usano le regole di [`pattern.match`]. Con i file `static/index.html` e `static/style.css` accanto allo script:

```lua no-run
local embed = require("@std.embed")

local site = embed.files("static/*")
print(site:read("static/index.html"))
print(site:exists("static/missing.html"))
```

## Compila un binario con i file

`luna build` trova le chiamate di `embed.file` e `embed.files` nel programma, e legge i file al momento della compilazione. Un binario compilato così gira ovunque, anche dopo che la directory è stata rimossa:

```sh
luna build app.lua -o app
```

Gli argomenti di `embed` devono essere stringhe letterali. Un percorso costruito a tempo di esecuzione, come `embed.file(dir .. "/x.sql")`, non viene trovato da `luna build`, e il binario fallisce quando la chiamata viene eseguita.

## Cosa può andare storto

- Un pattern senza file corrispondenti è un errore. `luna build` lo segnala, e sotto `luna run` la chiamata solleva un errore.
- Il lint `embed-unresolved` (`L1052`) segnala una chiamata che `luna build` non può risolvere, come un percorso che non è un letterale. Un lint di correttezza ferma la compilazione finché non sistemi la chiamata.
- Un file che cambia dopo la compilazione non è nel binario. Compila di nuovo per incorporare il testo modificato.

## Vedi anche

- [Rendi un binario più piccolo](size.md): quanto aggiunge ogni file al binario.
- [Leggi, scrivi e osserva i file](files.md): leggere i file a tempo di esecuzione, dal disco.
