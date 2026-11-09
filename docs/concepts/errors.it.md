---
title: Codici di errore
order: 50
---

# Codici di errore

Ogni messaggio stampato da luna ha un codice, come `E0201`. Il codice indica il tipo di problema, e resta lo stesso da una versione all'altra. Cerca un codice con `luna --explain`. Stampa che cosa significa il codice, un esempio e la correzione:

```sh
luna --explain E0201
```

```text
E0201 call-nil: a call of a variable that holds nil
```

Il codice ha anche un nome, qui `call-nil`. `luna --explain` accetta sia il codice sia il nome.

## Tre tipi di codice

- **E** è un errore. Luna si ferma, e il programma non parte o non finisce. `E0102` è un errore di sintassi. `E0204` è una chiamata di un campo che contiene `nil`.
- **W** è un avviso che luna dà da solo, per esempio sui lint di un programma al momento della compilazione. `W0401` è uno di questi.
- **L** è un lint. I lint vengono da `luna lint`, che controlla il tuo codice prima che giri. Ogni lint appartiene a un gruppo, e il gruppo imposta il livello predefinito.

I codici E sono raggruppati per parte di luna. `E00` riguarda file e processi. `E01` riguarda la sintassi Lua. `E02` riguarda gli errori a tempo di esecuzione. `E03` riguarda i moduli, `E04` `luna build`, `E05` `@std.embed`, `E06` i progetti, `E07` la riga di comando, `E08` `luna test` ed `E09` `luna fmt`.

## Gruppi e livelli dei lint

I gruppi di lint sono quelli di Clippy, e ognuno ha un livello predefinito:

| Gruppo | Livello predefinito | Che cosa trova |
|---|---|---|
| `correctness` | deny | Codice sbagliato. Fallisce a tempo di esecuzione, oppure non fa ciò che dice. |
| `suspicious` | warn | Codice che probabilmente è sbagliato. |
| `style` | warn | Codice che funziona ma si legge male. |
| `complexity` | warn | Codice più complicato del necessario. |
| `perf` | warn | Codice che lavora più del necessario. |
| `pedantic` | allow | Regole severe, disattivate per impostazione predefinita. |
| `annotations` | warn | Annotazioni LuaLS sbagliate o mancanti. |
| `doc` | warn | Problemi della documentazione, come un link a un nome che non esiste. |

Un livello è `allow`, `warn` o `deny`. `deny` rende il lint un errore. Cambia un livello in `[lint.levels]` di `Luna.toml`, oppure dalla riga di comando con `-A` (allow), `-W` (warn) e `-D` (deny). Il comando `luna lint -D warnings` trasforma ogni avviso in un errore, cosa utile per un job di integrazione continua.

## Gli errori fermano una compilazione

`luna build` rifiuta un programma che ha un lint di livello errore. Indica il lint e il codice, e non compila nulla:

```text
error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Il flag `--no-lint` compila comunque il programma. Usalo solo quando sai che il lint non si applica.

## Perché i codici

Un messaggio con un codice si può cercare, si può collegare dalla documentazione e resta stabile. Il testo di un codice può migliorare in una versione successiva, ma il suo significato non cambia. Per elencare ogni codice e ogni lint, leggi il [riferimento dei codici](../reference/codes.md). Per elencare i lint e i loro livelli, esegui `luna lint --list`.

Vedi anche: [Il tuo primo programma](../start/hello.md), dove leggi un errore e lo spieghi.
