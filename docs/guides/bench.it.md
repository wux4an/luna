---
title: Misura il codice
order: 30
---

# Misura il codice

`luna test --bench` esegue i benchmark di un progetto. Esegue i file che si chiamano `*_bench.lua` o `bench_*.lua`, uno alla volta. Ogni benchmark riporta quanto dura una chiamata e quante chiamate si eseguono al secondo.

## Scrivi un benchmark

Un file di benchmark richiede [`@std.bench`] e chiama [`bench.add`] con un nome e una funzione. Luna chiama la funzione molte volte e stampa una riga per ogni benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Esegui i benchmark del progetto con `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

I numeri dipendono dalla macchina e da ciò che essa esegue nello stesso momento. Esegui il benchmark due volte per vedere quanto cambiano. Il valore `±` è la deviazione standard relativa dei campioni.

## Confronta più funzioni

[`bench.group`] esegue i suoi benchmark uno dopo l'altro, e li stampa tutti insieme quando il gruppo finisce. Quello più veloce è contrassegnato. Gli altri mostrano quanto sono più lenti.

```lua no-run
local bench = require("@std.bench")

bench.group("repeat", function()
  bench.add("with string.rep", function()
    local _ = string.rep("x", 10)
  end)
  bench.add("with table.concat", function()
    local parts = {}
    for i = 1, 10 do parts[i] = "x" end
    local _ = table.concat(parts)
  end)
end)
```

## Leggi i numeri nel codice

[`bench.run`] misura una funzione e restituisce le statistiche. Non stampa nulla. Il risultato ha i campi `mean` (secondi per chiamata), `ops` (chiamate al secondo), `rsd` (la deviazione standard relativa in percentuale), `samples` e `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Misura un ciclo

Con `loop = true`, luna chiama la funzione una volta per campione, con un conteggio `n`. La funzione esegue da sola le `n` iterazioni. Usa questa forma quando il codice di preparazione deve restare fuori dal ciclo misurato.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## Cosa può andare storto

- `luna test --bench` stampa `no benchmarks found` quando nessun file corrisponde a `*_bench.lua` o `bench_*.lua`. Un file di test non viene eseguito come benchmark.
- I benchmark girano un file alla volta. Ogni file non ha un limite di tempo, a meno che tu non passi `--timeout`.
- Un benchmark che dura troppo poco dà numeri con un valore `±` alto. Dai alla funzione più lavoro per chiamata, oppure usa `loop = true`.

## Vedi anche

- [Organizza e filtra i test](tests.md): i file di test che `luna test` esegue per impostazione predefinita.
- [`@std.bench`]: le opzioni di ogni funzione e i campi di un risultato.
