---
title: Organizar y filtrar pruebas
order: 20
---

# Organizar y filtrar pruebas

`luna test` encuentra los archivos de pruebas de un proyecto, ejecuta cada uno en su propio proceso y muestra los resultados. Esta guía muestra cómo nombrar los archivos, agrupar las pruebas, ejecutar algunas y definir los límites.

## Nombrar los archivos de prueba

Nombra un archivo de prueba `test_*.lua` o `*_test.lua`. En un directorio, `luna test` encuentra estos archivos a cualquier profundidad, salvo en los directorios ocultos. En un proyecto, busca en `tests` y `src` por defecto. La clave `[test] paths` de `Luna.toml` cambia esa lista.

Un archivo que pasas en la línea de comandos se ejecuta, sea cual sea su nombre:

```sh
luna test
luna test tests/greet_test.lua
luna test tests
```

## Escribir una prueba

Un archivo de prueba requiere [`@std.test`] y llama a `test` con un nombre y una función. Dentro de la función, `test.eq` compara dos valores, en profundidad. Falla cuando son distintos:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greets by name", function()
  test.eq(greet.hello("Luna"), "Hello, Luna!")
end)
```

Ejecutar el archivo muestra una línea por cada prueba:

```text
tests/greet_test.lua (0.23 s)
  ✓ greets by name

src/greet.lua (0.18 s)
  ✓ doc: greet.hello (block 1)

2 test(s) in 2 file(s): 2 passed, 0 failed (0.2 s)
```

## Agrupar pruebas con describe

[`test.describe`] agrupa pruebas bajo un nombre. El nombre de cada prueba pasa a ser `grupo > prueba`, y el filtro usa ese nombre completo. Un grupo puede contener grupos. [`test.before_each`] ejecuta su función antes de cada prueba del grupo, y [`test.after_each`] la ejecuta después de cada una:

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

## Ejecutar una prueba por cada caso

[`test.each`] crea una prueba por cada caso de una lista. Un caso es una tabla. Su campo `name` da nombre a la prueba. Sin nombre, la prueba se llama `case 1`, `case 2` y así sucesivamente:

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

## Omitir una prueba o marcarla como pendiente

[`test.skip`] deja una prueba en el archivo sin ejecutarla. [`test.todo`] nombra una prueba que todavía tienes que escribir. Ambas se informan, y ninguna hace fallar la ejecución. [`test.only`] ejecuta solo las pruebas marcadas con él, y omite las demás del archivo. Quita `only` antes de hacer commit.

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

La prueba que falla en esta salida es `errors > raises on a number`. Su función no lanza un error, así que [`test.raises`] falla. El linter añade su línea `help:` porque la llamada pasa un número a una función que recibe una cadena. El código de salida de la ejecución es `1`.

## Ejecutar las pruebas que coinciden con un nombre

`--filter` recibe un patrón de Lua. luna ejecuta solo las pruebas cuyo nombre completo coincide con él. En un patrón, escapa los caracteres `-`, `.` y `(` con `%`:

```sh
luna test --filter 'greet > says' tests/features_test.lua
```

```text
tests/features_test.lua (0.12 s)
  ✓ greet > says hello

1 test(s) in 1 file(s): 1 passed, 0 failed (0.1 s)
```

## Ejecutar archivos en paralelo y poner un límite de tiempo

`-j` define cuántos archivos se ejecutan a la vez. `--timeout` define los segundos que puede durar un archivo. Un archivo que dura más se detiene, y falla:

```sh
luna test -j 4 --timeout 10
```

Sin estas opciones, luna usa los ajustes `[test]` de `Luna.toml`. Los valores por defecto son un archivo por núcleo y 60 segundos. Consulta [Luna.toml](../reference/toml.md).

## Comparar un valor con una snapshot

[`test.snapshot`] compara un valor con el texto que guardó una ejecución anterior. La primera ejecución escribe la snapshot junto al archivo de prueba, en `__snapshots__`. Cuando la salida cambia a propósito, ejecuta `luna test --update-snapshots` para escribir el texto cambiado:

```lua no-run
local test = require("@std.test")
local greet = require("greet")

test("greeting", function()
  test.snapshot(greet.hello("Luna"), "greeting")
end)
```

## Comprobar los ejemplos de la documentación

Los ejemplos de los comentarios de documentación y de las guías también se ejecutan como pruebas. En la salida de arriba, `src/greet.lua` ejecuta `doc: greet.hello (block 1)`. Consulta [Documentar tu código](document.md).

## Qué puede salir mal

Cada problema tiene un código. Ejecuta `luna --explain` con el código para ver el texto completo.

| Código | Significado | Qué hacer |
|---|---|---|
| `E0801` | Una prueba falló: una aserción no se cumplió, o la prueba lanzó un error. | Lee el valor esperado y el real en el mensaje. |
| `E0802` | El proceso de un archivo terminó con un error o una señal. | Ejecuta el archivo solo con `luna test <file>` y lee el error. |
| `E0803` | Un archivo superó su límite de tiempo. | Sube `--timeout`, o haz la prueba lenta más rápida. |
| `E0804` | Un archivo terminó antes de informar sus resultados, por ejemplo tras `os.exit`. | Quita la llamada a `os.exit` de la prueba. |

Sin un archivo que coincida con el patrón, `luna test` imprime `no tests found` y sale con `0`. Consulta [Solución de problemas](../help/troubleshooting.md).

## Ver también

- [Medir el rendimiento del código](bench.md): los benchmarks de los archivos `*_bench.lua`.
- [`@std.test`]: cada función del módulo de pruebas.
