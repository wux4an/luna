---
title: Meça o código com benchmarks
order: 30
---

# Meça o código com benchmarks

`luna test --bench` executa os benchmarks de um projeto. Ele roda os arquivos chamados `*_bench.lua` ou `bench_*.lua`, um arquivo por vez. Cada benchmark informa quanto tempo leva uma chamada e quantas chamadas são executadas por segundo.

## Escreva um benchmark

Um arquivo de benchmark requer [`@std.bench`] e chama [`bench.add`] com um nome e uma função. O luna chama a função muitas vezes e imprime uma linha para cada benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Execute os benchmarks do projeto com `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

Os números dependem da máquina e do que mais ela executa. Execute o benchmark duas vezes para ver quanto eles mudam. O valor `±` é o desvio padrão relativo das amostras.

## Compare várias funções

[`bench.group`] executa os seus benchmarks um após o outro, e os imprime juntos quando o grupo termina. A mais rápida é marcada. As outras mostram quantas vezes são mais lentas.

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

## Leia os números no código

[`bench.run`] mede uma função e retorna as estatísticas. Ela não imprime nada. O resultado tem os campos `mean` (segundos por chamada), `ops` (chamadas por segundo), `rsd` (o desvio padrão relativo, em porcentagem), `samples` e `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Meça um laço

Com `loop = true`, o luna chama a função uma vez para cada amostra, com uma contagem `n`. A função executa as `n` iterações por conta própria. Use esta forma quando o código de preparação deve ficar fora do laço medido.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## O que pode dar errado

- `luna test --bench` imprime `no benchmarks found` quando nenhum arquivo casa com `*_bench.lua` ou `bench_*.lua`. Um arquivo de teste não é executado como benchmark.
- Os benchmarks rodam um arquivo por vez. Cada arquivo não tem limite de tempo, a menos que você passe `--timeout`.
- Um benchmark que roda por pouco tempo dá números com um valor `±` alto. Dê mais trabalho à função em cada chamada, ou use `loop = true`.

## Veja também

- [Organize e filtre testes](tests.md): os arquivos de teste que `luna test` executa por padrão.
- [`@std.bench`]: as opções de cada função e os campos de um resultado.
