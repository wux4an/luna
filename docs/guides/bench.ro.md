---
title: Măsoară performanța codului
order: 30
---

# Măsoară performanța codului

`luna test --bench` rulează benchmark-urile unui proiect. Rulează fișierele numite `*_bench.lua` sau `bench_*.lua`, câte un fișier pe rând. Fiecare benchmark arată cât durează un apel și câte apeluri rulează pe secundă.

## Scrie un benchmark

Un fișier de benchmark cere [`@std.bench`] și apelează [`bench.add`] cu un nume și o funcție. Luna apelează funcția de multe ori și afișează câte o linie pentru fiecare benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Rulează benchmark-urile proiectului cu `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

Numerele depind de mașină și de ce mai rulează pe ea. Rulează benchmark-ul de două ori ca să vezi cât se schimbă. Valoarea `±` este abaterea standard relativă a eșantioanelor.

## Compară mai multe funcții

[`bench.group`] rulează benchmark-urile sale unul după altul și le afișează împreună la finalul grupului. Cel mai rapid este marcat. Celelalte arată cu cât sunt mai lente.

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

## Citește rezultatele în cod

[`bench.run`] măsoară o funcție și returnează statisticile. Nu afișează nimic. Rezultatul are câmpurile `mean` (secunde pe apel), `ops` (apeluri pe secundă), `rsd` (abaterea standard relativă, în procente), `samples` și `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Măsoară o buclă

Cu `loop = true`, luna apelează funcția o dată pentru fiecare eșantion, cu un număr `n`. Funcția rulează ea însăși cele `n` iterații. Folosește această formă când codul de pregătire trebuie să rămână în afara buclei măsurate.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## Ce poate merge prost

- `luna test --bench` afișează `no benchmarks found` când niciun fișier nu se potrivește cu `*_bench.lua` sau `bench_*.lua`. Un fișier de test nu rulează ca benchmark.
- Benchmark-urile rulează câte un fișier pe rând. Fiecare fișier nu are limită de timp, decât dacă dai `--timeout`.
- Un benchmark care rulează prea scurt dă numere cu o valoare `±` mare. Dă funcției mai multă muncă per apel sau folosește `loop = true`.

## Vezi și

- [Organizează și filtrează testele](tests.md): fișierele de test pe care `luna test` le rulează implicit.
- [`@std.bench`]: opțiunile fiecărei funcții și câmpurile unui rezultat.
