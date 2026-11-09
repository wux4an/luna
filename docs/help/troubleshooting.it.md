---
title: Risoluzione dei problemi
order: 20
---

# Risoluzione dei problemi

Ogni sezione inizia con il testo che luna stampa, copiato da un'esecuzione reale. Poi dà la causa e la soluzione. I messaggi di luna seguono `LUNA_LANG`, e i codici restano gli stessi. I messaggi qui sotto sono in inglese.

## Comando o flag sconosciuto

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Causa: il nome del comando non è uno di quelli che luna ha. Quando luna trova un nome simile, lo suggerisce.

Soluzione: leggi i comandi con `luna --help`, e i flag di un comando con `luna <command> --help`. Il codice di uscita è `2`.

## Uno script non viene trovato

```text
luna: cannot open missing.lua: No such file or directory
```

Causa: il percorso è sbagliato. Un percorso relativo parte dalla directory corrente.

Soluzione: controlla il percorso, oppure esegui il comando dalla directory che contiene lo script.

## Un modulo non viene trovato

```text
error[E0301]: module not found: helper
  --> main.lua:1
   |
 1 | local helper = require("helper")
   | ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
   |
   = note: searched in:
    ./helper.lua
    ./lib/helper.lua
   = note: `luna --explain E0301`
```

Causa: `require("helper")` cerca `helper.lua` accanto allo script di ingresso, e poi nella sua directory `lib/`. Il messaggio elenca i posti in cui ha cercato.

Soluzione: sposta `helper.lua` accanto allo script di ingresso, o dentro `lib/`. Oppure cambia il nome nel `require`. I moduli di `@std` si chiamano `@std.<name>`, come in `require("@std.fs")`.

## Un campo è nil

```text
error[E0204]: attempt to call field 'raed' (a nil value)
  --> typo.lua:2:10
   |
 2 | print(fs.raed("x"))
   |          ^^^^
   |
   = note: `luna --explain E0204`
   = help: found by the linter: L1002 undefined-field: Undefined field `raed`.
stack traceback:
	typo.lua:2: in main chunk
```

Causa: `fs.raed` non è un campo del modulo. Il nome è scritto male. Il linter ha trovato il campo e lo segnala nella riga `help:`.

Soluzione: controlla l'ortografia nel riferimento del modulo. Per esempio, `fs.read` legge un file. La riga `help:` compare solo quando luna può eseguire il linter. Serve che `HOME` o `LUNA_CACHE_DIR` siano impostate, e che `LUNA_LINT` non sia `off`.

## Una stringa non è chiusa

```text
error[E0103]: unfinished string near '"unclosed'
  --> syntax.lua:1:7
   |
 1 | print("unclosed
   |       ^^^^^^^^^
   |
   = note: `luna --explain E0103`
   = help: found by the linter: L1000 parse-error: Missed symbol `"`.
```

Causa: la stringa inizia con `"` e nessun `"` la chiude su quella riga.

Soluzione: chiudi la stringa. Per un testo che occupa più righe, usa una stringa lunga, che inizia con `[[` e finisce con `]]`.

## Luna.toml viene rifiutato

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Causa: un nome di pacchetto usa lettere minuscole, cifre, `_` e `-`, e inizia con una lettera. Il nome `Hello` viola la regola.

Soluzione: scrivi `name = "hello"`. Un progetto senza una tabella `[package]` fallisce con `Luna.toml: package: required table` e codice `E0603`. Ogni chiave e i suoi valori ammessi sono in [Luna.toml](../reference/toml.md).

## Un target viene rifiutato

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Causa: luna compila solo binari Linux. Windows, macOS e WebAssembly sono previsti.

Soluzione: compila per uno dei target in [Target e modalità di ottimizzazione](../reference/targets.md).

## Un file di output per più target

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Causa: `-o` indica un solo file. Più target richiedono un file ciascuno.

Soluzione: rimuovi `-o`, oppure esegui `luna build` una volta per ogni target con il suo `-o`.

## Nessun posto per la cache

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Causa: `luna build` conserva la sua cache in una directory. Usa `LUNA_CACHE_DIR`, poi `XDG_CACHE_HOME`, poi `HOME`. Nessuna di queste è impostata in un ambiente vuoto, come `env -i`.

Soluzione: imposta `HOME`, oppure imposta `LUNA_CACHE_DIR` su una directory in cui puoi scrivere. Vedi [Variabili d'ambiente](../reference/environment.md).

## Nessun test trovato

```text
no tests found
```

Causa: nessun file della directory si chiama `test_*.lua` o `*_test.lua`. In questo caso luna esce con `0`, quindi un controllo in uno script non fallisce.

Soluzione: dai ai file di test il nome `*_test.lua`, oppure passa un file direttamente a `luna test`: `luna test tests/greet_test.lua`.

## Un file di test non esiste

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Causa: il percorso dato a `luna test` non esiste.

Soluzione: controlla il percorso. Un percorso relativo parte dalla directory corrente.

## Un test fallisce

```text
sample_test.lua (0.10 s)
  ✗ adds
      sample_test.lua:2: expected 3, got 2
  ✓ works

failures:
  sample_test.lua › adds
      sample_test.lua:2: expected 3, got 2
  = note: `luna --explain E0801`

2 test(s) in 1 file(s): 1 passed, 1 failed (0.1 s)
```

Causa: un'asserzione non è valida, oppure il test ha sollevato un errore. La riga è quella dell'asserzione. Il messaggio dice che cosa ci si aspettava e che cosa è arrivato.

Soluzione: correggi il codice, oppure il valore atteso se l'aspettativa è sbagliata. Il codice `E0801` è spiegato da `luna --explain E0801`.

## Il formattatore cambierebbe un file

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Causa: `luna fmt --check` confronta ogni file con il suo testo formattato. Indica i file che differiscono e termina con `1`.

Soluzione: esegui `luna fmt` senza `--check`, che scrive il testo formattato. Poi esegui di nuovo `luna fmt --check`.

## Errore a tempo di esecuzione con un traceback

Uno script che fallisce stampa l'errore con il suo codice, poi un traceback. Il traceback elenca le righe in esecuzione, con l'ultima per prima. Vedi [Codici di errore e di lint](../reference/codes.md) per il codice.

## Vedi anche

- [Il comando luna](../reference/cli.md): ogni comando e flag.
- [Codici di errore e di lint](../reference/codes.md): che cosa significa ogni codice.
