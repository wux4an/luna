---
title: Organizzare e filtrare i test
order: 20
---

# Organizzare e filtrare i test

`luna test` trova i file di test di un progetto, esegue ciascuno nel suo processo e stampa i risultati. Questa guida mostra come dare un nome ai file, raggruppare i test, eseguirne alcuni e impostare i limiti.

## Dare un nome ai file di test

Chiama un file di test `test_*.lua` o `*_test.lua`. In una directory, `luna test` trova questi file a qualsiasi profondità, tranne nelle directory nascoste. In un progetto, cerca in `tests` e `src` per impostazione predefinita. La chiave `[test] paths` di `Luna.toml` cambia questa lista.

Un file che passi sulla riga di comando viene eseguito, qualunque sia il suo nome:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Scrivere un test

Un file di test richiede [`@std.test`] e chiama `test` con un nome e una funzione. Dentro la funzione, `test.eq` confronta due valori, in profondità. Fallisce quando sono diversi:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Eseguire il file stampa una riga per ogni test:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Raggruppare i test con describe

[`test.describe`] raggruppa i test sotto un nome. Il nome di ogni test diventa `group > test`, e il filtro usa quel nome completo. Un gruppo può contenere altri gruppi. [`test.before_each`] esegue la sua funzione prima di ogni test del gruppo, e [`test.after_each`] ne esegue una dopo ogni test:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.describe("greet", function()
  local name
  test.before_each(function() name = "Luna" end)

  test("says hello", function()
    test.eq(greet.hello(name), "Hello, Luna!")
  end)
end)
```

## Eseguire un test per ogni caso

[`test.each`] crea un test per ogni caso di una lista. Un caso è una tabella. Il suo campo `name` dà il nome al test. Senza un nome, il test si chiama `case 1`, `case 2` e così via:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test.each({
  { name = "Ada", want = "Hello, Ada!" },
  { name = "Bo", want = "Hello, Bo!" },
}, function(case)
  test.eq(greet.hello(case.name), case.want)
end)
```

## Saltare un test o segnarlo come todo

[`test.skip`] mantiene un test nel file senza eseguirlo. [`test.todo`] indica un test che devi ancora scrivere. Entrambi vengono segnalati, e nessuno dei due fa fallire l'esecuzione. [`test.only`] esegue solo i test segnati con esso, e salta gli altri del file. Rimuovi `only` prima di fare commit.

```text
tests/features_test.lua (0.08 s)
  ✓ greet > says hello
  ✓ greet > Ada
  ✓ greet > Bo
  - greet > needs a terminal (skipped)
  - greet > greets in Spanish (todo)
  ✗ errors > raises on a number
      tests/features_test.lua:21: expected an error

failures:
  tests/features_test.lua › errors > raises on a number
      tests/features_test.lua:21: expected an error
      = help: found by the linter: L1003 param-type-mismatch: Cannot assign `integer` to parameter `string`.
  = note: `luna --explain E0801`

4 test(s) in 1 file(s): 3 passed, 1 failed, 1 skipped, 1 todo (5.3 s)
```

Il test che fallisce in questo output è `errors > raises on a number`. La sua funzione non genera un errore, quindi [`test.raises`] fallisce. Il linter aggiunge la sua riga `help:` perché la chiamata passa un numero a una funzione che vuole una stringa. Il codice di uscita dell'esecuzione è `1`.

## Eseguire i test che corrispondono a un nome

`--filter` accetta un pattern Lua. luna esegue solo i test il cui nome completo corrisponde. In un pattern, fai l'escape dei caratteri `-`, `.` e `(` con `%`:

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Eseguire i file in parallelo e impostare un limite di tempo

`-j` imposta quanti file girano nello stesso momento. `--timeout` imposta il numero di secondi che un file può impiegare. Un file che va oltre viene fermato, e fallisce:

```sh
luna test -j 4 --timeout 10
```

Senza questi flag, luna usa le impostazioni `[test]` di `Luna.toml`. I valori predefiniti sono un file per core e 60 secondi. Vedi [Luna.toml](../reference/toml.md).

## Confrontare un valore con uno snapshot

[`test.snapshot`] confronta un valore con il testo che un'esecuzione precedente ha salvato. La prima esecuzione scrive lo snapshot accanto al file di test, in `__snapshots__`. Quando l'output cambia di proposito, esegui `luna test --update-snapshots` per scrivere il testo modificato:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Controllare gli esempi nella documentazione

Anche gli esempi nei commenti di documentazione e nelle guide girano come test. Nell'output qui sopra, `src/greet.lua` esegue `doc: greet.hello (block 1)`. Vedi [Documentare il codice](document.md).

## Cosa può andare storto

Ogni problema ha un codice. Esegui `luna --explain` con il codice per il testo completo.

| Codice | Significato | Cosa fare |
|---|---|---|
| `E0801` | Un test è fallito: un'asserzione non è valida, oppure il test ha generato un errore. | Leggi il valore atteso e quello effettivo nel messaggio. |
| `E0802` | Il processo di un file è terminato con un errore o un segnale. | Esegui il file da solo con `luna test <file>` e leggi l'errore. |
| `E0803` | Un file ha superato il suo limite di tempo. | Alza `--timeout`, oppure rendi più veloce il test lento. |
| `E0804` | Un file è terminato prima di riportare i suoi risultati, per esempio dopo `os.exit`. | Rimuovi la chiamata a `os.exit` dal test. |

Senza un file che corrisponda al pattern, `luna test` stampa `no tests found` ed esce con `0`. Vedi [Risoluzione dei problemi](../help/troubleshooting.md).

## Vedi anche

- [Misurare il codice](bench.md): i benchmark dei file `*_bench.lua`.
- [`@std.test`]: ogni funzione del modulo di test.
