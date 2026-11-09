---
title: Mesura el codi
order: 30
---

# Mesura el codi

`luna test --bench` executa els benchmarks d'un projecte. Executa els fitxers que es diuen `*_bench.lua` o `bench_*.lua`, un fitxer cada vegada. Cada benchmark indica quant triga una crida i quantes crides s'executen per segon.

## Escriu un benchmark

Un fitxer de benchmark requereix [`@std.bench`] i crida [`bench.add`] amb un nom i una funció. Luna crida la funció moltes vegades i imprimeix una línia per a cada benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Executa els benchmarks del projecte amb `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

Els números depenen de la màquina i del que hi executa al mateix temps. Executa el benchmark dues vegades per veure quant canvien. El valor `±` és la desviació estàndard relativa de les mostres.

## Compara diverses funcions

[`bench.group`] executa els seus benchmarks un rere l'altre, i els imprimeix junts quan acaba el grup. El més ràpid queda marcat. Els altres mostren quant més lents són:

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

## Llegeix els números en el codi

[`bench.run`] mesura una funció i retorna les estadístiques. No imprimeix res. El resultat té els camps `mean` (segons per crida), `ops` (crides per segon), `rsd` (la desviació estàndard relativa en percentatge), `samples` i `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Mesura un bucle

Amb `loop = true`, Luna crida la funció una vegada per cada mostra, amb un comptador `n`. La funció executa ella mateixa les `n` iteracions. Fes servir aquesta forma quan el codi de preparació ha de quedar fora del bucle mesurat.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## Què pot sortir malament

- `luna test --bench` imprimeix `no benchmarks found` quan cap fitxer coincideix amb `*_bench.lua` o `bench_*.lua`. Un fitxer de prova no s'executa com a benchmark.
- Els benchmarks s'executen un fitxer rere l'altre. Cada fitxer no té límit de temps tret que passis `--timeout`.
- Un benchmark que dura massa poc dona números amb un valor `±` gran. Dona més feina a cada crida, o fes servir `loop = true`.

## Vegeu també

- [Organitza i filtra les proves](tests.md): els fitxers de prova que `luna test` executa per defecte.
- [`@std.bench`]: les opcions de cada funció i els camps d'un resultat.
