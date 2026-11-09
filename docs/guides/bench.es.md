---
title: Medir el código con benchmarks
order: 30
---

# Medir el código con benchmarks

`luna test --bench` ejecuta los benchmarks de un proyecto. Corre los archivos llamados `*_bench.lua` o `bench_*.lua`, de uno en uno. Cada benchmark informa cuánto tarda una llamada y cuántas llamadas se ejecutan por segundo.

## Escribir un benchmark

Un archivo de benchmark requiere [`@std.bench`] y llama a [`bench.add`] con un nombre y una función. Luna llama a la función muchas veces e imprime una línea por cada benchmark:

```lua no-run
local bench = require("@std.bench")
local greet = require("greet")

bench.add("hello", function()
  greet.hello("Luna")
end)
```

Ejecuta los benchmarks del proyecto con `luna test --bench`:

```sh
luna test --bench
```

```text
tests/greet_bench.lua (1.35 s)
  hello               801 ns/op  ±12.6%  1 247 822 ops/s

1 benchmark(s) in 1 file(s), 0 failed (1.4 s)
```

Los números dependen de la máquina y de lo que más esté corriendo en ella. Ejecuta el benchmark dos veces para ver cuánto cambian. El valor `±` es la desviación estándar relativa de las muestras.

## Comparar varias funciones

[`bench.group`] ejecuta sus benchmarks uno tras otro, y los imprime juntos cuando termina el grupo. El más rápido se marca. Los demás muestran cuánto más lentos son.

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

## Leer los números en código

[`bench.run`] mide una función y devuelve las estadísticas. No imprime nada. El resultado tiene los campos `mean` (segundos por llamada), `ops` (llamadas por segundo), `rsd` (la desviación estándar relativa en porcentaje), `samples` e `iterations`.

```lua no-run
local bench = require("@std.bench")

local result = bench.run(function()
  local parts = {}
  for i = 1, 10 do parts[i] = "x" end
  local _ = table.concat(parts)
end)
print(result.ops > 0)
```

## Medir un bucle

Con `loop = true`, luna llama a la función una vez por muestra, con un conteo `n`. La función ejecuta ella misma las `n` iteraciones. Usa esta forma cuando el código de preparación debe quedar fuera del tiempo medido.

```lua no-run
local bench = require("@std.bench")

bench.add("fill", function(n)
  local t = {}
  for i = 1, n do t[i] = i end
end, { loop = true })
```

## Qué puede salir mal

- `luna test --bench` imprime `no benchmarks found` cuando ningún archivo coincide con `*_bench.lua` o `bench_*.lua`. Un archivo de prueba no se ejecuta como benchmark.
- Los benchmarks se ejecutan de uno en uno por archivo. Cada archivo no tiene límite de tiempo, salvo que pases `--timeout`.
- Un benchmark que dura muy poco da números con un valor `±` grande. Dale a la función más trabajo por llamada, o usa `loop = true`.

## Ver también

- [Organizar y filtrar pruebas](tests.md): los archivos de prueba que `luna test` ejecuta por defecto.
- [`@std.bench`]: las opciones de cada función y los campos de un resultado.
