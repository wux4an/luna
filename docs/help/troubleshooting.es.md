---
title: Solución de problemas
order: 20
---

# Solución de problemas

Cada sección empieza con el texto que imprime luna, copiado de una ejecución real. Después da la causa y la solución. Los mensajes de luna siguen `LUNA_LANG`, y los códigos siguen siendo los mismos. Los mensajes de abajo están en inglés.

## Comando o bandera desconocidos

```text
error[E0702]: luna: unknown command 'buld' (did you mean 'build'?)
   = help: Run 'luna --help' for usage.
   = note: `luna --explain E0702`
```

Causa: el nombre del comando no es uno que luna tenga. Cuando luna encuentra uno parecido, lo sugiere.

Solución: lee los comandos con `luna --help`, y las banderas de un comando con `luna <command> --help`. El código de salida es `2`.

## No se encuentra un script

```text
luna: cannot open missing.lua: No such file or directory
```

Causa: la ruta es incorrecta. Una ruta relativa empieza en el directorio actual.

Solución: revisa la ruta, o ejecuta el comando desde el directorio que contiene el script.

## No se encuentra un módulo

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

Causa: `require("helper")` busca `helper.lua` junto al script de entrada, y después en su directorio `lib/`. El mensaje enumera los lugares donde buscó.

Solución: mueve `helper.lua` junto al script de entrada, o a `lib/`. O cambia el nombre en el `require`. Los módulos de `@std` se nombran `@std.<name>`, como en `require("@std.fs")`.

## Un campo es nil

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

Causa: `fs.raed` no es un campo del módulo. El nombre está mal escrito. El linter encontró el campo y lo indica en la línea `help:`.

Solución: comprueba la escritura con la referencia del módulo. Por ejemplo, `fs.read` lee un archivo. La línea `help:` aparece solo cuando luna puede ejecutar el linter. Necesita que `HOME` o `LUNA_CACHE_DIR` estén definidas, y `LUNA_LINT` no debe ser `off`.

## Una cadena no está cerrada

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

Causa: la cadena empieza con `"` y ninguna `"` la cierra en esa línea.

Solución: cierra la cadena. Para un texto que ocupa varias líneas, usa una cadena larga, que empieza con `[[` y termina con `]]`.

## Luna.toml se rechaza

```text
error[E0604]: Luna.toml: package.name: must match [a-z][a-z0-9_-]* (at most 64 characters)
   = note: `luna --explain E0604`
```

Causa: un nombre de paquete usa letras minúsculas, dígitos, `_` y `-`, y empieza con una letra. El nombre `Hello` incumple la regla.

Solución: escribe `name = "hello"`. Un proyecto sin una tabla `[package]` falla con `Luna.toml: package: required table` y el código `E0603`. Cada clave y sus valores permitidos están en [Luna.toml](../reference/toml.md).

## Un target se rechaza

```text
error[E0403]: windows/amd64: operating system not supported yet
   = note: `luna --explain E0403`
```

Causa: luna solo compila binarios de Linux. Windows, macOS y WebAssembly están planificados.

Solución: compila para uno de los targets de [Targets y modos de optimización](../reference/targets.md).

## Un archivo de salida para varios targets

```text
error[E0408]: -o needs a single target (2 given): with several, each binary is <name>-<os>-<arch>
   = note: `luna --explain E0408`
```

Causa: `-o` nombra un solo archivo. Varios targets necesitan un archivo cada uno.

Solución: quita `-o`, o ejecuta `luna build` una vez por cada target con su propio `-o`.

## No hay dónde poner la caché

```text
error[E0406]: nowhere to put the cache: set LUNA_CACHE_DIR (or HOME)
   = note: `luna --explain E0406`
```

Causa: `luna build` guarda su caché en un directorio. Usa `LUNA_CACHE_DIR`, luego `XDG_CACHE_HOME` y luego `HOME`. Ninguna de ellas está definida en un entorno vacío, como `env -i`.

Solución: define `HOME`, o define `LUNA_CACHE_DIR` con un directorio donde puedas escribir. Consulta [Variables de entorno](../reference/environment.md).

## No se encuentran pruebas

```text
no tests found
```

Causa: ningún archivo del directorio se llama `test_*.lua` o `*_test.lua`. En este caso luna sale con `0`, así que una comprobación en un script no falla.

Solución: nombra los archivos de prueba `*_test.lua`, o pasa un archivo directamente a `luna test`: `luna test tests/greet_test.lua`.

## Un archivo de prueba no existe

```text
error[E0611]: does not exist: nothing_here.lua
   = note: `luna --explain E0611`
```

Causa: la ruta que diste a `luna test` no existe.

Solución: revisa la ruta. Una ruta relativa empieza en el directorio actual.

## Una prueba falla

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

Causa: una aserción no se cumplió, o la prueba lanzó un error. La línea es la de la aserción. El mensaje indica qué se esperaba y qué llegó.

Solución: corrige el código, o el valor esperado si la expectativa es incorrecta. El código `E0801` lo explica `luna --explain E0801`.

## El formateador cambiaría un archivo

```text
unformatted.lua
luna fmt: 1 of 1 file(s) would change
```

Causa: `luna fmt --check` compara cada archivo con su texto formateado. Indica los archivos que difieren y sale con `1`.

Solución: ejecuta `luna fmt` sin `--check`, que escribe el texto formateado. Después ejecuta `luna fmt --check` otra vez.

## Error en tiempo de ejecución con un traceback

Un script que falla imprime el error con su código, y después un traceback. El traceback lista las líneas que se estaban ejecutando, la última primero. Consulta [Códigos de error y de lint](../reference/codes.md) para el código.

## Consulta también

- [El comando luna](../reference/cli.md): cada comando y bandera.
- [Códigos de error y de lint](../reference/codes.md): lo que significa cada código.
