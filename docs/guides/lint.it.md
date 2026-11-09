---
title: Configurare il linter
order: 40
---

# Configurare il linter

`luna lint` controlla il codice Lua alla ricerca di bug, errori e problemi di stile. Ogni segnalazione ha un codice, un nome, un gruppo e un livello. Il livello decide se la segnalazione è un errore, un avviso o silenziosa. Questa guida mostra come leggere le segnalazioni, cambiare i loro livelli e correggere ciò che luna può correggere.

## Eseguire il linter

Esegui `luna lint` in un progetto (una directory con un `Luna.toml`, o dentro una) per controllarne i file. Fuori da un progetto, `luna lint` senza percorsi fallisce con l'errore `E0612`: indica i file o le directory da controllare. Passagli un percorso per controllare solo quel file o quella directory:

```sh
luna lint
luna lint src/typo.lua
```

Questo file ha un campo scritto male, `raed` invece di `read`:

```text
local fs = require("@std.fs")
print(fs.raed("x"))
```

L'output predefinito mostra il codice, la riga del sorgente e una nota con il nome e il gruppo:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

L'opzione `--format short` stampa una riga per ogni segnalazione. È utile negli editor e negli script:

```sh
luna lint --format short src/typo.lua
```

```text
src/typo.lua:2:10: error[L1002]: Undefined field `raed`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Usa `luna --explain` con il codice o il nome per leggere cosa significa il lint e come correggerlo. Per esempio, `luna --explain L1002` e `luna --explain undefined-field` spiegano lo stesso lint.

## Cambiare il livello per una sola esecuzione

Ogni opzione accetta un codice, un nome o un gruppo:

- `-A` (allow) silenzia il lint.
- `-W` (warn) lo segnala come avviso.
- `-D` (deny) lo rende un errore.

`-D warnings` trasforma ogni avviso in un errore. Usalo in CI, così un avviso fa fallire la compilazione. Questo file ha una variabile locale non usata:

```lua no-run
local unused = 1
print("hi")
```

```text
src/unused.lua:1:7: error[L3001]: Unused local `unused`.
luna lint: 1 error(s), 0 warning(s) in 1 file(s)
```

Lo stesso file con `-A unused-local` non produce alcun output:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Il codice di uscita di `luna lint` è `1` quando c'è un errore, e `0` altrimenti. Gli avvisi non cambiano il codice di uscita, a meno che `-D` non li trasformi in errori. L'output predefinito dello stesso file mostra l'avviso:

```text
warning[L3001]: Unused local `unused`.
  --> src/unused.lua:1:7
   |
 1 | local unused = 1
   |       ^^^^^^
   |
   = note: `unused-local` (style): `luna --explain L3001`

luna lint: 0 error(s), 1 warning(s) in 1 file(s)
```

## Impostare i livelli in Luna.toml

Imposta i livelli di un progetto in `[lint.levels]`. Una chiave è un codice, un nome o un gruppo, e il suo valore è `"allow"`, `"warn"` o `"deny"`:

```toml
[lint.levels]
pedantic = "warn"
unused-local = "allow"
L3005 = "deny"
```

Le opzioni della riga di comando prevalgono su `Luna.toml`. I gruppi e i loro livelli predefiniti sono in [Codici di errore e di lint](../reference/codes.md).

## Zittire una riga

Quando una segnalazione è corretta per una riga, zittiscila con un commento sopra la riga. Usa il nome del lint dopo i due punti:

```lua no-run
---@diagnostic disable-next-line: undefined-field
print(require("@std.fs").raed("x"))
```

Con il commento, `luna lint` non segnala nulla per questo file:

```text
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

## Correggere ciò che luna può correggere

`luna lint --fix` applica le correzioni sicure. Poi segnala ciò che resta. Per esempio, rimuove `= nil` da una variabile locale che parte senza valore, e trasforma `not (x == 2)` in `x ~= 2`. Prima della correzione, il file era:

```text
local x = nil
local y = 1
print(y)
print(not (x == 2))
```

```text
luna lint: fixed 2 problem(s) in 1 file(s)
luna lint: 0 error(s), 0 warning(s) in 0 file(s)
```

Dopo la correzione, il file dice:

```lua no-run
local x
local y = 1
print(y)
print(x ~= 2)
```

## Fermare una compilazione per un errore

`luna build` esegue il linter prima di compilare un programma. Una segnalazione con livello `deny` ferma la compilazione, e la compilazione la riporta con il codice `E0412`:

```text
error[L1002]: Undefined field `raed`.
  --> src/typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `undefined-field` (correctness): `luna --explain L1002`

error[E0412]: 1 lint error(s) in the program: fix them, or build with --no-lint
```

Correggi la segnalazione, oppure compila con `--no-lint` se devi compilare comunque il programma. Lo stesso vale per `luna run` e `luna test`: dopo un errore, mostrano la riga di aiuto del linter, e `--no-lint` la disattiva.

## Saltare file

Aggiungi pattern glob a `exclude` in `[lint]` per saltare file e directory. I pattern sono relativi al progetto:

```toml
[lint]
exclude = ["vendor/**"]
globals = ["love"]
```

`globals` elenca i nomi globali che il progetto definisce. Il linter non li segnala come non definiti.

## Cosa può andare storto

- `luna lint` non segnala nulla per un file che ha un problema: controlla che il file sia dentro i percorsi che hai dato, e che `exclude` non lo escluda.
- Il linter ha bisogno di una directory di cache. Senza `HOME`, `LUNA_CACHE_DIR` o `XDG_CACHE_HOME`, si ferma con un errore. Vedi [Variabili d'ambiente](../reference/environment.md).
- `LUNA_LINT=off` disattiva i controlli in `luna build`, `luna run` e `luna test`. `luna lint` continua a funzionare.

## Vedi anche

- [Codici di errore e di lint](../reference/codes.md): i gruppi, i codici e i loro livelli.
- [Luna.toml](../reference/toml.md): la tabella `[lint]`.
- [Formattare il codice](format.md): il layout del codice, che il linter controlla anche.
